import {test} from 'node:test';
import assert from 'node:assert/strict';
import {parseWeatherState} from '../renderer/weather_contract.mjs';
const fixture=()=>({gameId:'test',forecastDigest:'a'.repeat(64),issuedAt:'2026-09-01T12:00:00Z',validAt:'2026-09-02T12:00:00Z',payload:{id:'fixture',version:'3.1',location:{name:'Illustrative test fixture'},units:{temperature:'fahrenheit'},time:{localTimeOfDay:.5},updatedAt:'2026-09-01T12:00:00Z',current:{temperature:72,tempMin:65,tempMax:78,conditionCode:'rain'},forecast:[{label:'Thu',tempMin:65,tempMax:78,conditionCode:'rain'}]}});
test('weather bridge admits the complete bound payload, not stale or partial data',()=>{const s=fixture();assert.equal(parseWeatherState(JSON.stringify(s)).payload.current.temperature,72);assert.throws(()=>parseWeatherState({...s,forecastDigest:'wrong'}));s.payload.updatedAt='2026-09-01T13:00:00Z';assert.throws(()=>parseWeatherState(s));});
test('weather ranges, condition codes and non-finite values are rejected',()=>{for(const change of [{conditionCode:'made-up'},{tempMax:10},{temperature:NaN}]){const s=fixture();Object.assign(s.payload.current,change);assert.throws(()=>parseWeatherState(s));}});
test('an optional matte is a CSS colour or nothing', () => {
  const s = fixture();
  assert.equal(parseWeatherState({...s, matte: 'rgba(28, 27, 25, 0.28)'}).matte, 'rgba(28, 27, 25, 0.28)');
  assert.equal(parseWeatherState({...s, matte: '#1c1b19'}).matte, '#1c1b19');
  assert.equal(parseWeatherState(s).matte, undefined);
  assert.throws(() => parseWeatherState({...s, matte: 'url(x)'}));
});

test('a published game with no saved forecast binds its weather to the game itself', () => {
  const s = fixture();
  assert.equal(parseWeatherState({...s, forecastDigest: ''}).forecastDigest, '');
  assert.throws(() => parseWeatherState({...s, forecastDigest: 'wrong'}));
});
