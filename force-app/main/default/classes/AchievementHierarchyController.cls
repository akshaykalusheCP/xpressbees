/**
 * ――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――
 * Class Name      : AchievementHierarchyController
 * Author          : <YourName>
 * Created Date    : May 13, 2026
 * Last Modified By: <YourName>
 * Last Modified On: May 13, 2026
 * Description     : This class implements for......
 *
 * Change History  :
 *  Date          │   Author     │   Change
 * ――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――
 *  May 13, 2026  │ <YourName>   │ Initial version
 * ――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――
 */

public class AchievementHierarchyController {

	@AuraEnabled(cacheable=true)
	public static void doSomething() {
		// Your logic here
	}

	public class HierarchyRow {

		@AuraEnabled
		public String id;

		@AuraEnabled
		public String name;

		@AuraEnabled
		public String level;

		@AuraEnabled
		public String period;

		@AuraEnabled
		public Decimal revenueTarget;

		@AuraEnabled
		public Decimal revenueAopTarget;

		@AuraEnabled
		public Decimal revenueDesiredTarget;

		@AuraEnabled
		public Decimal revenueAchievement;

		@AuraEnabled
		public Decimal volumeTarget;

		@AuraEnabled
		public Decimal volumeAopTarget;

		@AuraEnabled
		public Decimal volumeDesiredTarget;

		@AuraEnabled
		public Decimal volumeAchievement;

		@AuraEnabled
		public Decimal revenueAttainment;

		@AuraEnabled
		public Decimal revenueAopAttainment;

		@AuraEnabled
		public Decimal revenueDesiredAttainment;

		@AuraEnabled
		public Decimal volumeAttainment;

		@AuraEnabled
		public Decimal volumeAopAttainment;

		@AuraEnabled
		public Decimal volumeDesiredAttainment;

		@AuraEnabled
		public String status;

		@AuraEnabled
		public List<HierarchyRow> children;

		@AuraEnabled
		public String periodType;
	}

	@AuraEnabled(cacheable=true)
	public static List<HierarchyRow>
	getHierarchyData() {

		return buildHierarchy(null);
	}

	@AuraEnabled(cacheable=true)
	public static List<String>
	getAvailableMonths() {

		Set<String> periodSet = new Set<String>();

		for (Zone_Target__c zt : [
			SELECT Period__c
			FROM Zone_Target__c
			WHERE Period__c != null
		]) {
			periodSet.add(zt.Period__c);
		}

		List<String> periods =
			new List<String>(periodSet);

		periods.sort();

		return periods;
	}

	@AuraEnabled(cacheable=true)
	public static List<HierarchyRow>
	getHierarchyDataForPeriod(String period) {

		return buildHierarchy(period);
	}

	@AuraEnabled
	public static void refreshAchievements() {

		TargetAchievementService.refreshAchievements();
	}

	private static List<HierarchyRow>
	buildHierarchy(String filterPeriod) {

		// =================================================
		// FINAL RESULT
		// =================================================

		List<HierarchyRow> zones =
			new List<HierarchyRow>();

		// =================================================
		// MAPS
		// =================================================

		Map<Id, HierarchyRow> zoneMap =
			new Map<Id, HierarchyRow>();

		Map<Id, HierarchyRow> territoryMap =
			new Map<Id, HierarchyRow>();

		// =================================================
		// ZONES
		// =================================================

		List<Zone_Target__c> zoneList;

		if (String.isNotBlank(filterPeriod)) {
			zoneList = [
				SELECT Id,
					Name,
					Period__c,
					Revenue_Target__c,
					AOP_Revenue_Target_in_Lacs__c,
					Period_Label__c,
					Revenue_Achievement__c,
					Volumne_Target__c,
					AOP_Volume_Target_Tons__c,
					Volumne_Achievement__c,
					Revenue_Attainment__c,
					Volume_Attainment__c
				FROM Zone_Target__c
				WHERE Period__c = :filterPeriod
			];
		} else {
			zoneList = [
				SELECT Id,
					Name,
					Period__c,
					Revenue_Target__c,
					AOP_Revenue_Target_in_Lacs__c,
					Period_Label__c,
					Revenue_Achievement__c,
					Volumne_Target__c,
					AOP_Volume_Target_Tons__c,
					Volumne_Achievement__c,
					Revenue_Attainment__c,
					Volume_Attainment__c
				FROM Zone_Target__c
			];
		}

		for (Zone_Target__c zt : zoneList) {

			HierarchyRow row =
				new HierarchyRow();

			row.id = zt.Id;

			row.name = zt.Name;

			row.level = 'Zone';

			row.period = zt.Period__c;

			row.periodType = zt.Period_Label__c;

			row.revenueTarget =
				zt.Revenue_Target__c;

			row.revenueDesiredTarget =
				zt.Revenue_Target__c;

			row.revenueAopTarget =
				zt.AOP_Revenue_Target_in_Lacs__c;

			row.revenueAchievement =
				zt.Revenue_Achievement__c;

			row.volumeTarget =
				zt.Volumne_Target__c;

			row.volumeDesiredTarget =
				zt.Volumne_Target__c;

			row.volumeAopTarget =
				zt.AOP_Volume_Target_Tons__c;

			row.volumeAchievement =
				zt.Volumne_Achievement__c;

			row.revenueAttainment =
				zt.Revenue_Attainment__c;

			row.revenueDesiredAttainment =
				zt.Revenue_Attainment__c;

			row.revenueAopAttainment =
				calculateAttainment(
					zt.Revenue_Achievement__c,
					zt.AOP_Revenue_Target_in_Lacs__c
				);

			row.volumeAttainment =
				zt.Volume_Attainment__c;

			row.volumeDesiredAttainment =
				zt.Volume_Attainment__c;

			row.volumeAopAttainment =
				calculateAttainment(
					zt.Volumne_Achievement__c,
					zt.AOP_Volume_Target_Tons__c
				);

			row.status =
				getStatus(
					zt.Revenue_Attainment__c
				);

			row.children =
				new List<HierarchyRow>();

			zoneMap.put(zt.Id, row);

			zones.add(row);
		}

		// =================================================
		// TERRITORIES
		// =================================================

		List<Territory_Target__c> territoryList;

		if (String.isNotBlank(filterPeriod)) {
			territoryList = [
				SELECT Id,
					Name,
					Period__c,
					Zone_Target__c,
					Period_Label__c,

					Revenue_Target__c,
					AOP_Revenue_Target_in_Lacs__c,
					Revenue_Achievement__c,

					Volumne_Target__c,
					AOP_Volume_Target_Tons__c,
					Volumne_Achievement__c,

					Revenue_Attainment__c,
					Volume_Attainment__c
				FROM Territory_Target__c
				WHERE Period__c = :filterPeriod
			];
		} else {
			territoryList = [
				SELECT Id,
					Name,
					Period__c,
					Zone_Target__c,
					Period_Label__c,

					Revenue_Target__c,
					AOP_Revenue_Target_in_Lacs__c,
					Revenue_Achievement__c,

					Volumne_Target__c,
					AOP_Volume_Target_Tons__c,
					Volumne_Achievement__c,

					Revenue_Attainment__c,
					Volume_Attainment__c
				FROM Territory_Target__c
			];
		}

		for (Territory_Target__c tt : territoryList) {

			HierarchyRow row =
				new HierarchyRow();

			row.id = tt.Id;

			row.name = tt.Name;

			row.level = 'Territory';

			row.period = tt.Period__c;

			row.periodType = tt.Period_Label__c;

			row.revenueTarget =
				tt.Revenue_Target__c;

			row.revenueDesiredTarget =
				tt.Revenue_Target__c;

			row.revenueAopTarget =
				tt.AOP_Revenue_Target_in_Lacs__c;

			row.revenueAchievement =
				tt.Revenue_Achievement__c;

			row.volumeTarget =
				tt.Volumne_Target__c;

			row.volumeDesiredTarget =
				tt.Volumne_Target__c;

			row.volumeAopTarget =
				tt.AOP_Volume_Target_Tons__c;

			row.volumeAchievement =
				tt.Volumne_Achievement__c;

			row.revenueAttainment =
				tt.Revenue_Attainment__c;

			row.revenueDesiredAttainment =
				tt.Revenue_Attainment__c;

			row.revenueAopAttainment =
				calculateAttainment(
					tt.Revenue_Achievement__c,
					tt.AOP_Revenue_Target_in_Lacs__c
				);

			row.volumeAttainment =
				tt.Volume_Attainment__c;

			row.volumeDesiredAttainment =
				tt.Volume_Attainment__c;

			row.volumeAopAttainment =
				calculateAttainment(
					tt.Volumne_Achievement__c,
					tt.AOP_Volume_Target_Tons__c
				);

			row.status =
				getStatus(
					tt.Revenue_Attainment__c
				);

			row.children =
				new List<HierarchyRow>();

			territoryMap.put(tt.Id, row);

			// ── ATTACH TO ZONE ──────────────

			if (
				zoneMap.containsKey(
					tt.Zone_Target__c
				)
			) {

				zoneMap
					.get(tt.Zone_Target__c)
					.children
					.add(row);
			}
		}

		// =================================================
		// MEMBERS
		// =================================================

		List<Member_Target__c> memberList;

		if (String.isNotBlank(filterPeriod)) {
			memberList = [
				SELECT Id,
					Name,
					Period__c,
					Territory_Target__c,

					Revenue_Target__c,
					AOP_Revenue_Target_in_Lacs__c,
					Achieved_Revenue__c,
					Period_Label__c,
					Volumne_Target__c,
					AOP_Volume_Target_Tons__c,
					Achieved_Volume__c,

					Revenue_Attainment__c,
					Volume_Attainment__c
				FROM Member_Target__c
				WHERE Period__c = :filterPeriod
			];
		} else {
			memberList = [
				SELECT Id,
					Name,
					Period__c,
					Territory_Target__c,

					Revenue_Target__c,
					AOP_Revenue_Target_in_Lacs__c,
					Achieved_Revenue__c,
					Period_Label__c,
					Volumne_Target__c,
					AOP_Volume_Target_Tons__c,
					Achieved_Volume__c,

					Revenue_Attainment__c,
					Volume_Attainment__c
				FROM Member_Target__c
			];
		}

		for (Member_Target__c mt : memberList) {

			HierarchyRow row =
				new HierarchyRow();

			row.id = mt.Id;

			row.name = mt.Name;

			row.level = 'Member';

			row.period = mt.Period__c;

			row.periodType = mt.Period_Label__c;

			row.revenueTarget =
				mt.Revenue_Target__c;

			row.revenueDesiredTarget =
				mt.Revenue_Target__c;

			row.revenueAopTarget =
				mt.AOP_Revenue_Target_in_Lacs__c;

			row.revenueAchievement =
				mt.Achieved_Revenue__c;

			row.volumeTarget =
				mt.Volumne_Target__c;

			row.volumeDesiredTarget =
				mt.Volumne_Target__c;

			row.volumeAopTarget =
				mt.AOP_Volume_Target_Tons__c;

			row.volumeAchievement =
				mt.Achieved_Volume__c;

			row.revenueAttainment =
				mt.Revenue_Attainment__c;

			row.revenueDesiredAttainment =
				mt.Revenue_Attainment__c;

			row.revenueAopAttainment =
				calculateAttainment(
					mt.Achieved_Revenue__c,
					mt.AOP_Revenue_Target_in_Lacs__c
				);

			row.volumeAttainment =
				mt.Volume_Attainment__c;

			row.volumeDesiredAttainment =
				mt.Volume_Attainment__c;

			row.volumeAopAttainment =
				calculateAttainment(
					mt.Achieved_Volume__c,
					mt.AOP_Volume_Target_Tons__c
				);

			row.status =
				getStatus(
					mt.Revenue_Attainment__c
				);

			// ── ATTACH TO TERRITORY ─────────

			if (
				territoryMap.containsKey(
					mt.Territory_Target__c
				)
			) {

				territoryMap
					.get(mt.Territory_Target__c)
					.children
					.add(row);
			}
		}

		return zones;
	}

	private static Decimal calculateAttainment(
		Decimal achievement,
		Decimal target
	) {

		Decimal achievedValue =
			achievement == null ? 0 : achievement;

		if (target == null || target <= 0) {
			return 0;
		}

		return (achievedValue / target).setScale(4);
	}

	private static String getStatus(
    	Decimal attainment
	) {

		if (attainment == null) {
			return 'No Data';
		}

		if (attainment < 0.4) {
			return 'Critical';
		}

		if (attainment < 0.7) {
			return 'Risk';
		}

		if (attainment < 1) {
			return 'On Track';
		}

		return 'Exceeded';
	}

}