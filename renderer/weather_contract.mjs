const codes=new Set(['clear','partly-cloudy','cloudy','overcast','fog','drizzle','rain','heavy-rain','thunderstorm','snow','sleet','hail','windy']);
export function parseWeatherState(raw){
 const s=typeof raw==='string'?JSON.parse(raw):raw,p=s?.payload;
 if(!s || !p || p.version!=='3.1' || typeof s.gameId!=='string' || !/^([a-f0-9]{64})?$/.test(s.forecastDigest??'') || !p.id || !p.location?.name || !['celsius','fahrenheit'].includes(p.units?.temperature) || !Array.isArray(p.forecast) || p.forecast.length<1 || p.forecast.length>7 || !Number.isFinite(Date.parse(p.updatedAt)) || !Number.isFinite(Date.parse(s.validAt)) || !Number.isFinite(Date.parse(s.issuedAt))) throw Error('Incomplete weather context');
 for(const row of [p.current,...p.forecast]){if(!row || !codes.has(row.conditionCode) || ![row.tempMin,row.tempMax].every(Number.isFinite) || row.tempMin>row.tempMax)throw Error('Invalid weather observation');}
 if(!Number.isFinite(p.current.temperature) || !Number.isFinite(p.time?.localTimeOfDay) || p.time.localTimeOfDay<0 || p.time.localTimeOfDay>1)throw Error('Invalid weather scene');
 if(s.issuedAt!==p.updatedAt)throw Error('Weather source time mismatch');
 if(s.matte!==undefined && !(typeof s.matte==='string' && /^(rgba?\([^)]*\)|#[0-9a-f]{6,8})$/i.test(s.matte)))throw Error('Invalid weather matte');
 return s;
}
