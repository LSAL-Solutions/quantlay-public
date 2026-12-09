"""Validate this synthetic report pack, not the production report contract.

Run from any directory: python3 path/to/validate_fixtures.py [fixture.json]
No external dependencies or network calls.
"""

from __future__ import annotations

import json
import math
import sys
from datetime import datetime
from pathlib import Path


def require(value: bool, message: str) -> None:
    if not value:
        raise ValueError(message)


def close(left: float, right: float, name: str) -> None:
    require(math.isclose(left, right, abs_tol=1e-10), f'{name}: {left} != {right}')


def at(value: str) -> datetime:
    stamp = datetime.fromisoformat(value.replace('Z', '+00:00'))
    require(stamp.tzinfo is not None, 'Timestamp needs a timezone')
    return stamp


def validate(bundle: dict) -> dict:
    require(bundle['object'] == 'QuantlayReportTemplateFixtureV1', 'Wrong fixture object')
    require(bundle['sample'] is True, 'Fixture must be marked sample')
    game = bundle['game']['gameId']
    records = bundle['evidence']
    evidence = {item['id']: item for item in records}
    require(len(evidence) == len(records), 'Duplicate evidence ID')
    reports = bundle['reports']
    require([r['checkpoint'] for r in reports] == ['pregame','q1','half','q3','q4','final'], 'Missing checkpoint')
    require(len({r['id'] for r in reports}) == len(reports), 'Duplicate report ID')
    scores = {'DAL': 0, 'PHI': 0}
    previous = None
    claims = set()
    for record in records:
        require(record['gameId'] == game, 'Evidence belongs to another game')
        require(record['sample'] is True, 'Evidence must be synthetic')
        require(record['sourceRef'].startswith('synthetic://'), 'Unexpected fixture source')
        if record['kind'] == 'forecast':
            probs = record['probabilities']
            require(all(0 <= p <= 1 for p in probs.values()), 'Invalid game probability')
            close(sum(probs.values()), 1, 'win/loss/tie partition')
    for report in reports:
        checkpoint = report['checkpoint']
        require(report['gameId'] == game and report['sample'] is True, 'Report identity/sample mismatch')
        require(report['previousReportId'] == previous, 'Broken report sequence')
        require(report['baseReportId'] == reports[0]['id'], 'Wrong base report')
        previous = report['id']
        require(at(report['generatedAt']) >= at(report['knowledgeCutoff']), 'Generation precedes cutoff')
        for ref in report['evidenceIds']:
            require(ref in evidence, f'Unknown evidence: {ref}')
            record = evidence[ref]
            require(at(record['availableAt']) <= at(report['knowledgeCutoff']), f'Future knowledge in {checkpoint}: {ref}')
            if record['kind'] == 'observed':
                require(at(record['eventTime']) <= at(report['eventCutoff']), f'Future observed event: {ref}')
            if record['kind'] == 'market':
                require(at(record['quotedAt']) <= at(report['knowledgeCutoff']), f'Future quote: {ref}')
        for claim in report['claims']:
            require(claim['id'] not in claims, 'Duplicate claim ID')
            claims.add(claim['id'])
            require(bool(claim['evidenceIds']), 'Claim has no evidence')
            require(set(claim['evidenceIds']) <= set(report['evidenceIds']), 'Claim evidence outside report')
        obs = evidence[f'{checkpoint}-observed']
        for team in scores:
            require(obs['periodPoints'][team] >= 0, 'Negative points')
            scores[team] += obs['periodPoints'][team]
            require(scores[team] == obs['score'][team], 'Quarter scores do not reconcile')
        require(0 <= obs['phiSacks'] <= obs['phiPressuredDropbacks'] <= obs['phiDropbacks'], 'Pressure counts invalid')
        for comp in report['marketComparisons']:
            quote = evidence[comp['quoteId']]
            forecast = evidence[comp['forecastId']]
            require(quote['id'] in report['evidenceIds'] and forecast['id'] in report['evidenceIds'], 'Unbound comparison')
            require(comp['event'] == quote['event'], 'Different contract in comparison')
            projections = {p['id']: p for p in forecast['contractForecasts']}
            require(comp['forecastEventId'] in projections, 'Unknown forecast event')
            projection = projections[comp['forecastEventId']]
            require(projection['event'] == quote['event'], 'Forecast projects a different contract')
            for field in ['pWin','pLose','pPush']:
                close(comp[field],projection[field],f'Bound forecast {field}')
            require(forecast['stateRevision'] == report['stateRevision'], 'Stale forecast')
            require(not quote['suspended'], 'Cannot use suspended quote')
            probs = [comp[k] for k in ['pWin','pLose','pPush']]
            require(all(0 <= p <= 1 for p in probs), 'Invalid settlement probabilities')
            close(sum(probs),1,'settlement partition')
            odds = quote['americanOdds']
            dec = 1+odds/100 if odds>0 else 1+100/abs(odds)
            close(comp['decimalOdds'],dec,'decimal odds')
            close(comp['breakEven'],1/dec,'break-even')
            other = quote['counterpart']['americanOdds']
            other_dec = 1+other/100 if other>0 else 1+100/abs(other)
            no_vig = (1/dec)/(1/dec+1/other_dec)
            close(comp['proportionalNoVig'],no_vig,'proportional no-vig')
            decisive = comp['pWin']+comp['pLose']
            require(decisive>0,'All-push comparison')
            close(comp['probabilityGapNoVig'],comp['pWin']/decisive-no_vig,'probability gap')
            close(comp['expectedNetReturnPerUnit'],comp['pWin']*(dec-1)-comp['pLose'],'EV')
            require(comp['verdict']=='sample_only_no_recommendation','Synthetic market cannot be a recommendation')
        if checkpoint=='q4':
            require(scores['DAL']==scores['PHI'],'OT example needs tied regulation')
            require(report['marketStatus']=='suspended' and not report['marketComparisons'],'Suspended market misrepresented')
            require(report['forecastStatus']=='unavailable_overtime_not_admitted','Unsupported OT forecast misrepresented')
    settled = reports[-1]['settlement']
    close(settled['homeMargin'],scores['PHI']-scores['DAL'],'final margin')
    close(settled['totalPoints'],sum(scores.values()),'final total')
    spread = evidence['pregame-spread']['event']['line']
    total = evidence['pregame-total']['event']['line']
    require(settled['PHI_minus_3_5']=='loss' and settled['homeMargin']+spread<0,'Spread settlement wrong')
    require(settled['DAL_plus_3_5']=='win','Other spread side settlement wrong')
    require(settled['over_47_5']=='win' and settled['totalPoints']>total,'Total settlement wrong')
    require(reports[-1]['forecastStatus']=='settled_not_forecast','Final is not a forecast')
    scenario = bundle['scenario']
    require(scenario['sample'] and scenario['gameId']==game,'Scenario identity mismatch')
    c, r = scenario['population'], scenario['result']
    require(0<c['condition']<=c['eligible'],'Invalid conditional denominator')
    for suffix in ['','condition_and_']:
        n = c['eligible'] if not suffix else c['condition']
        a,b,j = c[suffix+'PHI_win'],c[suffix+'over_47_5'],c[suffix+'joint']
        require(0<=a<=n and 0<=b<=n,'Impossible marginal count')
        require(max(0,a+b-n)<=j<=min(a,b),'Impossible joint count')
    remainder = c['eligible']-c['condition']
    ra, rb, rj = [c[k]-c['condition_and_'+k] for k in ['PHI_win','over_47_5','joint']]
    require(0<=ra<=remainder and 0<=rb<=remainder,'Invalid complement counts')
    require(max(0,ra+rb-remainder)<=rj<=min(ra,rb),'Invalid complementary joint counts')
    for target, count, denom in [('basePHIWin','PHI_win','eligible'),('conditionalPHIWin','condition_and_PHI_win','condition'),('baseOver47_5','over_47_5','eligible'),('conditionalOver47_5','condition_and_over_47_5','condition'),('baseJoint','joint','eligible'),('conditionalJoint','condition_and_joint','condition'),('conditionShare','condition','eligible')]:
        close(r[target],c[count]/c[denom],target)
    require(not math.isclose(r['conditionalJoint'],r['conditionalPHIWin']*r['conditionalOver47_5']), 'Fixture must demonstrate dependence')
    return {'checkpoints':len(reports),'evidenceRecords':len(records),'claims':len(claims),'marketComparisons':sum(len(r['marketComparisons']) for r in reports),'scenario':'conditional joint counts reconcile','notice':'Synthetic fixture checks only; prose entailment and production integration require separate review.'}


if __name__ == '__main__':
    path = Path(sys.argv[1]) if len(sys.argv)>1 else Path(__file__).with_name('fixtures.json')
    try:
        print(json.dumps(validate(json.loads(path.read_text())),indent=2))
    except (ValueError, KeyError, TypeError) as exc:
        print(f'Invalid fixture: {exc}',file=sys.stderr)
        raise SystemExit(1) from exc
