-- Scoutly flight route seed. Placeholder fares flagged in attributes (price_placeholder, fare_inferred).
-- airline_confirmed=false means the airline was not named in the source list for that city pair.
BEGIN;
INSERT INTO partners (slug, name, service_type, status) SELECT 'scoutly-airline-afriqiyah-airways', 'Afriqiyah Airways', 'airline', 'active' WHERE NOT EXISTS (SELECT 1 FROM partners WHERE slug = 'scoutly-airline-afriqiyah-airways');
INSERT INTO partners (slug, name, service_type, status) SELECT 'scoutly-airline-berniq-airways', 'Berniq Airways', 'airline', 'active' WHERE NOT EXISTS (SELECT 1 FROM partners WHERE slug = 'scoutly-airline-berniq-airways');
INSERT INTO partners (slug, name, service_type, status) SELECT 'scoutly-airline-buraq-air', 'Buraq Air', 'airline', 'active' WHERE NOT EXISTS (SELECT 1 FROM partners WHERE slug = 'scoutly-airline-buraq-air');
INSERT INTO partners (slug, name, service_type, status) SELECT 'scoutly-airline-egyptair', 'EgyptAir', 'airline', 'active' WHERE NOT EXISTS (SELECT 1 FROM partners WHERE slug = 'scoutly-airline-egyptair');
INSERT INTO partners (slug, name, service_type, status) SELECT 'scoutly-airline-fly-oya', 'Fly Oya', 'airline', 'active' WHERE NOT EXISTS (SELECT 1 FROM partners WHERE slug = 'scoutly-airline-fly-oya');
INSERT INTO partners (slug, name, service_type, status) SELECT 'scoutly-airline-ita-airways', 'ITA Airways', 'airline', 'active' WHERE NOT EXISTS (SELECT 1 FROM partners WHERE slug = 'scoutly-airline-ita-airways');
INSERT INTO partners (slug, name, service_type, status) SELECT 'scoutly-airline-libyan-airlines', 'Libyan Airlines', 'airline', 'active' WHERE NOT EXISTS (SELECT 1 FROM partners WHERE slug = 'scoutly-airline-libyan-airlines');
INSERT INTO partners (slug, name, service_type, status) SELECT 'scoutly-airline-medsky-airways', 'MedSky Airways', 'airline', 'active' WHERE NOT EXISTS (SELECT 1 FROM partners WHERE slug = 'scoutly-airline-medsky-airways');
INSERT INTO partners (slug, name, service_type, status) SELECT 'scoutly-airline-royal-jordanian', 'Royal Jordanian', 'airline', 'active' WHERE NOT EXISTS (SELECT 1 FROM partners WHERE slug = 'scoutly-airline-royal-jordanian');
INSERT INTO partners (slug, name, service_type, status) SELECT 'scoutly-airline-saudia', 'Saudia', 'airline', 'active' WHERE NOT EXISTS (SELECT 1 FROM partners WHERE slug = 'scoutly-airline-saudia');
INSERT INTO partners (slug, name, service_type, status) SELECT 'scoutly-airline-turkish-airlines', 'Turkish Airlines', 'airline', 'active' WHERE NOT EXISTS (SELECT 1 FROM partners WHERE slug = 'scoutly-airline-turkish-airlines');
WITH r(origin_code,origin_city,destination_code,destination_city,airline,airline_code,flight_number,dep_time,duration_minutes,fare,airline_confirmed) AS (VALUES
('MJI','Tripoli','TUN','Tunis','MedSky Airways','','XX580','06:15',75,120,true),
('MJI','Tripoli','TUN','Tunis','Libyan Airlines','LN','LN185','09:40',75,120,true),
('MJI','Tripoli','TUN','Tunis','Buraq Air','UZ','UZ295','13:05',75,120,true),
('MJI','Tripoli','TUN','Tunis','Berniq Airways','NB','NB585','17:20',75,120,true),
('MJI','Tripoli','TUN','Tunis','Afriqiyah Airways','8U','8U125','21:10',75,120,true),
('TUN','Tunis','MJI','Tripoli','MedSky Airways','','XX255','06:15',75,120,true),
('TUN','Tunis','MJI','Tripoli','Libyan Airlines','LN','LN685','09:40',75,120,true),
('TUN','Tunis','MJI','Tripoli','Buraq Air','UZ','UZ667','13:05',75,120,true),
('TUN','Tunis','MJI','Tripoli','Berniq Airways','NB','NB132','17:20',75,120,true),
('TUN','Tunis','MJI','Tripoli','Afriqiyah Airways','8U','8U216','21:10',75,120,true),
('MJI','Tripoli','CAI','Cairo','EgyptAir','MS','MS713','06:15',165,180,true),
('MJI','Tripoli','CAI','Cairo','Afriqiyah Airways','8U','8U264','09:40',165,180,true),
('MJI','Tripoli','CAI','Cairo','Berniq Airways','NB','NB596','13:05',165,180,true),
('MJI','Tripoli','CAI','Cairo','Fly Oya','','XX379','17:20',165,180,true),
('MJI','Tripoli','CAI','Cairo','Royal Jordanian','RJ','RJ142','21:10',165,180,true),
('CAI','Cairo','MJI','Tripoli','EgyptAir','MS','MS817','06:15',165,180,true),
('CAI','Cairo','MJI','Tripoli','Afriqiyah Airways','8U','8U368','09:40',165,180,true),
('CAI','Cairo','MJI','Tripoli','Berniq Airways','NB','NB284','13:05',165,180,true),
('CAI','Cairo','MJI','Tripoli','Fly Oya','','XX867','17:20',165,180,true),
('CAI','Cairo','MJI','Tripoli','Royal Jordanian','RJ','RJ630','21:10',165,180,true),
('MJI','Tripoli','IST','Istanbul','Turkish Airlines','TK','TK841','06:15',190,220,true),
('MJI','Tripoli','IST','Istanbul','MedSky Airways','','XX741','09:40',190,220,true),
('MJI','Tripoli','IST','Istanbul','Berniq Airways','NB','NB618','13:05',190,220,true),
('IST','Istanbul','MJI','Tripoli','Turkish Airlines','TK','TK302','06:15',190,220,true),
('IST','Istanbul','MJI','Tripoli','MedSky Airways','','XX202','09:40',190,220,true),
('IST','Istanbul','MJI','Tripoli','Berniq Airways','NB','NB879','13:05',190,220,true),
('MJI','Tripoli','SAW','Istanbul','Turkish Airlines','TK','TK259','06:15',195,200,false),
('MJI','Tripoli','SAW','Istanbul','MedSky Airways','','XX831','09:40',195,200,false),
('SAW','Istanbul','MJI','Tripoli','Turkish Airlines','TK','TK205','06:15',195,200,false),
('SAW','Istanbul','MJI','Tripoli','MedSky Airways','','XX777','09:40',195,200,false),
('MJI','Tripoli','JED','Jeddah','Saudia','SV','SV271','06:15',240,320,false),
('MJI','Tripoli','JED','Jeddah','Libyan Airlines','LN','LN230','09:40',240,320,false),
('JED','Jeddah','MJI','Tripoli','Saudia','SV','SV818','06:15',240,320,false),
('JED','Jeddah','MJI','Tripoli','Libyan Airlines','LN','LN880','09:40',240,320,false),
('MJI','Tripoli','AMM','Amman','Royal Jordanian','RJ','RJ473','06:15',190,240,true),
('AMM','Amman','MJI','Tripoli','Royal Jordanian','RJ','RJ297','06:15',190,240,true),
('MJI','Tripoli','FCO','Rome','ITA Airways','AZ','AZ863','06:15',200,260,true),
('MJI','Tripoli','FCO','Rome','MedSky Airways','','XX420','09:40',200,260,true),
('FCO','Rome','MJI','Tripoli','ITA Airways','AZ','AZ555','06:15',200,260,true),
('FCO','Rome','MJI','Tripoli','MedSky Airways','','XX137','09:40',200,260,true),
('MJI','Tripoli','MXP','Milan','ITA Airways','AZ','AZ415','06:15',210,250,false),
('MJI','Tripoli','MXP','Milan','MedSky Airways','','XX381','09:40',210,250,false),
('MXP','Milan','MJI','Tripoli','ITA Airways','AZ','AZ503','06:15',210,250,false),
('MXP','Milan','MJI','Tripoli','MedSky Airways','','XX885','09:40',210,250,false),
('MJI','Tripoli','BGY','Milan','Berniq Airways','NB','NB557','06:15',215,230,false),
('MJI','Tripoli','BGY','Milan','MedSky Airways','','XX168','09:40',215,230,false),
('BGY','Milan','MJI','Tripoli','Berniq Airways','NB','NB595','06:15',215,230,false),
('BGY','Milan','MJI','Tripoli','MedSky Airways','','XX718','09:40',215,230,false),
('MJI','Tripoli','BEN','Benghazi','Libyan Airlines','LN','LN360','06:15',65,60,false),
('MJI','Tripoli','BEN','Benghazi','Berniq Airways','NB','NB607','09:40',65,60,false),
('MJI','Tripoli','BEN','Benghazi','Afriqiyah Airways','8U','8U275','13:05',65,60,false),
('BEN','Benghazi','MJI','Tripoli','Libyan Airlines','LN','LN411','06:15',65,60,false),
('BEN','Benghazi','MJI','Tripoli','Berniq Airways','NB','NB683','09:40',65,60,false),
('BEN','Benghazi','MJI','Tripoli','Afriqiyah Airways','8U','8U326','13:05',65,60,false),
('MJI','Tripoli','SEB','Sabha','Libyan Airlines','LN','LN688','06:15',90,70,false),
('MJI','Tripoli','SEB','Sabha','Berniq Airways','NB','NB160','09:40',90,70,false),
('SEB','Sabha','MJI','Tripoli','Libyan Airlines','LN','LN319','06:15',90,70,false),
('SEB','Sabha','MJI','Tripoli','Berniq Airways','NB','NB566','09:40',90,70,false),
('MRA','Misrata','TUN','Tunis','MedSky Airways','','XX766','06:15',90,110,true),
('TUN','Tunis','MRA','Misrata','MedSky Airways','','XX783','06:15',90,110,true),
('MRA','Misrata','CAI','Cairo','Afriqiyah Airways','8U','8U148','06:15',175,190,true),
('MRA','Misrata','CAI','Cairo','Berniq Airways','NB','NB480','09:40',175,190,true),
('MRA','Misrata','CAI','Cairo','EgyptAir','MS','MS597','13:05',175,190,true),
('CAI','Cairo','MRA','Misrata','Afriqiyah Airways','8U','8U455','06:15',175,190,true),
('CAI','Cairo','MRA','Misrata','Berniq Airways','NB','NB524','09:40',175,190,true),
('CAI','Cairo','MRA','Misrata','EgyptAir','MS','MS648','13:05',175,190,true),
('MRA','Misrata','HBE','Alexandria','Berniq Airways','NB','NB867','06:15',150,170,true),
('HBE','Alexandria','MRA','Misrata','Berniq Airways','NB','NB386','06:15',150,170,true),
('MRA','Misrata','IST','Istanbul','Turkish Airlines','TK','TK708','06:15',200,210,true),
('IST','Istanbul','MRA','Misrata','Turkish Airlines','TK','TK542','06:15',200,210,true),
('MRA','Misrata','AMM','Amman','Royal Jordanian','RJ','RJ684','06:15',200,250,true),
('AMM','Amman','MRA','Misrata','Royal Jordanian','RJ','RJ384','06:15',200,250,true),
('BEN','Benghazi','CAI','Cairo','Berniq Airways','NB','NB866','06:15',150,200,false),
('BEN','Benghazi','CAI','Cairo','Afriqiyah Airways','8U','8U534','09:40',150,200,false),
('BEN','Benghazi','CAI','Cairo','EgyptAir','MS','MS574','13:05',150,200,false),
('CAI','Cairo','BEN','Benghazi','Berniq Airways','NB','NB631','06:15',150,200,false),
('CAI','Cairo','BEN','Benghazi','Afriqiyah Airways','8U','8U690','09:40',150,200,false),
('CAI','Cairo','BEN','Benghazi','EgyptAir','MS','MS339','13:05',150,200,false),
('BEN','Benghazi','AMM','Amman','Royal Jordanian','RJ','RJ359','06:15',180,260,false),
('BEN','Benghazi','AMM','Amman','Berniq Airways','NB','NB422','09:40',180,260,false),
('AMM','Amman','BEN','Benghazi','Royal Jordanian','RJ','RJ619','06:15',180,260,false),
('AMM','Amman','BEN','Benghazi','Berniq Airways','NB','NB273','09:40',180,260,false),
('BEN','Benghazi','HBE','Alexandria','Berniq Airways','NB','NB151','06:15',140,180,false),
('HBE','Alexandria','BEN','Benghazi','Berniq Airways','NB','NB493','06:15',140,180,false)
),
d AS (SELECT (CURRENT_DATE + g)::date AS day FROM generate_series(1,45) g),
ins AS (
 SELECT p.id AS partner_id,
        r.origin_code AS origin_code, r.origin_city AS origin_city,
        r.destination_code AS destination_code, r.destination_city AS destination_city,
        r.airline AS airline, r.airline_code AS airline_code, r.flight_number AS flight_number,
        r.duration_minutes AS duration_minutes, r.airline_confirmed AS airline_confirmed,
        r.origin_code||' - '||r.destination_code||' '||r.airline AS title,
        r.origin_city AS city,
        r.fare AS price,
        (r.origin_code||r.destination_code||r.flight_number||to_char(d.day,'YYYYMMDD')) AS seed_key,
        (d.day + r.dep_time::time) AS dep_ts,
        (d.day + r.dep_time::time + (r.duration_minutes||' minutes')::interval) AS arr_ts
 FROM r CROSS JOIN d
 JOIN partners p ON p.slug = 'scoutly-airline-' || trim(both '-' from regexp_replace(lower(r.airline), '[^a-z0-9]+', '-', 'g'))
)
INSERT INTO partner_listings (partner_id, type, title, city, country, description, price, active, attributes)
SELECT partner_id, 'flight', title, city, 'Libya', NULL, price, TRUE,
  jsonb_build_object(
    'origin_code', origin_code, 'origin_city', origin_city,
    'destination_code', destination_code, 'destination_city', destination_city,
    'departure_time', to_char(dep_ts,'YYYY-MM-DD"T"HH24:MI:SS'),
    'arrival_time', to_char(arr_ts,'YYYY-MM-DD"T"HH24:MI:SS'),
    'duration_minutes', duration_minutes,
    'flight_number', flight_number, 'airline_code', airline_code, 'airline', airline,
    'seats_available', 48,
    'price_placeholder', TRUE, 'fare_inferred', TRUE,
    'airline_confirmed', airline_confirmed,
    'source', 'route_seed', 'seed_key', seed_key
  )
FROM ins
WHERE NOT EXISTS (SELECT 1 FROM partner_listings l WHERE l.type='flight' AND l.attributes->>'seed_key' = ins.seed_key);
COMMIT;
-- NOTE: this seed covers a rolling 45-day window from the day it runs, so it
-- ends on 3 February 2027 when run on 20 December 2026. Searches past that date
-- return no flights until the window is extended. To extend, change DAYS in the
-- generator (45 above) and re-run; the seed_key attribute keeps it idempotent so
-- existing rows are skipped and only the new dates are inserted.
