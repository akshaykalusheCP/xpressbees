/**
 * Pre-prod seed: Zone -> Territory -> TSM (Team Member, Title = 'TSM').
 * Idempotent: matches existing records by Name, so it can be re-run safely.
 * "HO" rows are intentionally skipped.
 *
 * Order (handles the Territory.TSM__c <-> Team_Member.Territory__c circular dep):
 *   1. Title 'TSM'   2. Zones   3. Territories (no TSM yet)
 *   4. TSM Team Members (Title + Territory)   5. back-fill Territory.TSM__c
 */

// ── Source data ──────────────────────────────────────────────────────────────
// territory -> zone
Map<String, String> terrToZone = new Map<String, String>{
    'AMD' => 'West',     'BOM' => 'West',     'PNQ' => 'West',     'IND' => 'West',
    'BLR' => 'South 1',  'HYD' => 'South 1',
    'CCU' => 'East',
    'DEL' => 'North 1',  'RAJ' => 'North 1',
    'CHD' => 'North 2',  'UP & UK' => 'North 2',
    'COK' => 'South 2',  'MAA' => 'South 2'
};
// territory -> TSM name
Map<String, String> terrToTsm = new Map<String, String>{
    'AMD' => 'Rajen Surti',   'BOM' => 'Mohit Mathur',   'PNQ' => 'Ajit Satpute',
    'IND' => 'Vivek Pateria', 'BLR' => 'Lokesh B S',     'HYD' => 'Sajitha Manoharan',
    'CCU' => 'Ankur Pandey',  'DEL' => 'Ashwani Sharma', 'RAJ' => 'Raj Kumar',
    'CHD' => 'Anirudh Agarwal','UP & UK' => 'Sumit Manchanda',
    'COK' => 'Anoop Varghese','MAA' => 'Anoop Varghese'
};
// Anoop covers two territories; his own home territory:
Map<String, String> tsmHomeTerritoryOverride = new Map<String, String>{
    'Anoop Varghese' => 'COK'
};

// ── 1. Title 'TSM' ───────────────────────────────────────────────────────────
List<Title__c> titles = [SELECT Id FROM Title__c WHERE Name = 'TSM' LIMIT 1];
Title__c tsmTitle = titles.isEmpty() ? new Title__c(Name = 'TSM') : titles[0];
if (titles.isEmpty()) insert tsmTitle;
System.debug('Title TSM Id = ' + tsmTitle.Id);

// ── 2. Zones ─────────────────────────────────────────────────────────────────
Set<String> zoneNames = new Set<String>(terrToZone.values());
Map<String, Zone__c> zoneByName = new Map<String, Zone__c>();
for (Zone__c z : [SELECT Id, Name FROM Zone__c WHERE Name IN :zoneNames]) {
    zoneByName.put(z.Name, z);
}
List<Zone__c> zonesToInsert = new List<Zone__c>();
for (String zn : zoneNames) {
    if (!zoneByName.containsKey(zn)) zonesToInsert.add(new Zone__c(Name = zn));
}
if (!zonesToInsert.isEmpty()) insert zonesToInsert;
for (Zone__c z : zonesToInsert) zoneByName.put(z.Name, z);
System.debug('Zones ready: ' + zoneByName.keySet());

// ── 3. Territories (Zone set, TSM left blank for now) ────────────────────────
Map<String, Territory__c> terrByName = new Map<String, Territory__c>();
for (Territory__c t : [SELECT Id, Name, Zone_custom__c, TSM__c
                       FROM Territory__c WHERE Name IN :terrToZone.keySet()]) {
    terrByName.put(t.Name, t);
}
List<Territory__c> terrToUpsert = new List<Territory__c>();
for (String tn : terrToZone.keySet()) {
    Territory__c t = terrByName.containsKey(tn) ? terrByName.get(tn) : new Territory__c(Name = tn);
    t.Zone_custom__c = zoneByName.get(terrToZone.get(tn)).Id;
    terrToUpsert.add(t);
}
upsert terrToUpsert;
for (Territory__c t : terrToUpsert) terrByName.put(t.Name, t);
System.debug('Territories ready: ' + terrByName.keySet());

// ── 4. TSM Team Members (Title + home Territory) ─────────────────────────────
Set<String> tsmNames = new Set<String>(terrToTsm.values());
Map<String, Team_Member__c> tsmByName = new Map<String, Team_Member__c>();
for (Team_Member__c m : [SELECT Id, Name FROM Team_Member__c WHERE Name IN :tsmNames]) {
    tsmByName.put(m.Name, m);
}
// resolve each TSM's home territory (default: first territory they own)
Map<String, String> tsmHome = new Map<String, String>();
for (String tn : terrToTsm.keySet()) {
    String tsm = terrToTsm.get(tn);
    if (!tsmHome.containsKey(tsm)) tsmHome.put(tsm, tn);
}
tsmHome.putAll(tsmHomeTerritoryOverride);

List<Team_Member__c> tsmToUpsert = new List<Team_Member__c>();
for (String tsm : tsmNames) {
    Team_Member__c m = tsmByName.containsKey(tsm) ? tsmByName.get(tsm) : new Team_Member__c(Name = tsm);
    m.Title__c     = tsmTitle.Id;
    m.Territory__c = terrByName.get(tsmHome.get(tsm)).Id;
    tsmToUpsert.add(m);
}
upsert tsmToUpsert;
for (Team_Member__c m : tsmToUpsert) tsmByName.put(m.Name, m);
System.debug('TSM team members ready: ' + tsmByName.keySet());

// ── 5. Back-fill Territory.TSM__c ────────────────────────────────────────────
List<Territory__c> terrTsmUpdates = new List<Territory__c>();
for (String tn : terrToTsm.keySet()) {
    Territory__c t = terrByName.get(tn);
    t.TSM__c = tsmByName.get(terrToTsm.get(tn)).Id;
    terrTsmUpdates.add(t);
}
update terrTsmUpdates;
System.debug('Linked Territory.TSM__c for ' + terrTsmUpdates.size() + ' territories.');
System.debug('DONE: ' + zoneByName.size() + ' zones, ' + terrByName.size()
             + ' territories, ' + tsmByName.size() + ' TSM team members.');
