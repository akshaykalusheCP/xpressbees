@IsTest
public class TeamViewerControllerTest {

    @TestSetup
    static void setupData() {
        // Create roles
        List<UserRole> roles = new List<UserRole>{
            new UserRole(Name = 'Sales L1'),
            new UserRole(Name = 'Sales L2'),
            new UserRole(Name = 'Regional Manager'),
            new UserRole(Name = 'National Head')
        };
        insert roles;

        Map<String, Id> roleMap = new Map<String, Id>();
        for (UserRole ur : [SELECT Id, Name FROM UserRole]) {
            roleMap.put(ur.Name, ur.Id);
        }

        // Base profile for test users (non B2B/B2C)
        Profile standardProfile = [
            SELECT Id, Name
            FROM Profile
            WHERE Name = 'Standard User'
            LIMIT 1
        ];

        // Create a test user who will act as "current user" (non B2B/B2C)
        User currentUser = new User(
            FirstName = 'Current',
            LastName  = 'User',
            Email     = 'currentuser@test.com',
            Username  = 'currentuser@test.com.' + System.currentTimeMillis(),
            Alias     = 'curusr',
            TimeZoneSidKey     = 'Asia/Kolkata',
            LocaleSidKey       = 'en_US',
            EmailEncodingKey   = 'UTF-8',
            LanguageLocaleKey  = 'en_US',
            ProfileId          = standardProfile.Id
        );
        insert currentUser;

        // Create users with different roles
        List<User> users = new List<User>{
            new User(
                FirstName = 'User',
                LastName  = 'L1',
                Email     = 'userl1@test.com',
                Username  = 'userl1@test.com.' + System.currentTimeMillis(),
                Alias     = 'usr1',
                TimeZoneSidKey     = 'Asia/Kolkata',
                LocaleSidKey       = 'en_US',
                EmailEncodingKey   = 'UTF-8',
                LanguageLocaleKey  = 'en_US',
                ProfileId          = standardProfile.Id,
                UserRoleId         = roleMap.get('Sales L1')
            ),
            new User(
                FirstName = 'User',
                LastName  = 'Manager',
                Email     = 'manager@test.com',
                Username  = 'manager@test.com.' + System.currentTimeMillis(),
                Alias     = 'mngr',
                TimeZoneSidKey     = 'Asia/Kolkata',
                LocaleSidKey       = 'en_US',
                EmailEncodingKey   = 'UTF-8',
                LanguageLocaleKey  = 'en_US',
                ProfileId          = standardProfile.Id,
                UserRoleId         = roleMap.get('Regional Manager')
            )
        };
        insert users;
    }

    // ---------- Original test: covers NON B2B/B2C branch ----------
    @IsTest
    static void testGetTeamMembers_OtherProfile() {
        User testUser = [
            SELECT Id
            FROM User
            WHERE Email = 'currentuser@test.com'
            LIMIT 1
        ];

        System.runAs(testUser) {
            Test.startTest();
            List<User> teamMembers = TeamViewerController.getTeamMembers();
            Test.stopTest();

            System.assertNotEquals(null, teamMembers, 'Returned list should not be null');
            System.assert(teamMembers.size() > 0, 'At least one active user should be returned');

            // Verify that users with L1/L2/L3/L4 roles are excluded
            for (User u : teamMembers) {
                if (u.UserRole != null && u.UserRole.Name != null) {
                    Boolean hasRestrictedRole =
                        u.UserRole.Name.toLowerCase().contains('l1') ||
                        u.UserRole.Name.toLowerCase().contains('l2') ||
                        u.UserRole.Name.toLowerCase().contains('l3') ||
                        u.UserRole.Name.toLowerCase().contains('l4');

                    System.assertEquals(false, hasRestrictedRole,
                        'Restricted role found: ' + u.UserRole.Name);
                }
            }
        }
    }

    // ---------- New helper to find a profile containing "B2B"/"B2C" ----------
    private static Profile getProfileByType(String typeFragment) {
        List<Profile> profs = [
            SELECT Id, Name
            FROM Profile
            WHERE Name LIKE :('%' + typeFragment + '%')
            LIMIT 1
        ];
        return profs.isEmpty() ? null : profs[0];
    }

    // ---------- New test: covers B2B branch ----------
    @IsTest
    static void testGetTeamMembers_B2B() {
        Profile b2bProfile = getProfileByType('B2B');
        if (b2bProfile == null) {
            // If org does not have a B2B profile, just exit gracefully.
            System.debug('No B2B profile found – skipping B2B branch coverage');
            return;
        }

        UserRole nonRestrictedRole = [
            SELECT Id, Name
            FROM UserRole
            WHERE Name = 'Regional Manager'
            LIMIT 1
        ];

        User b2bUser = new User(
            FirstName = 'B2B',
            LastName  = 'User',
            Email     = 'b2buser@test.com',
            Username  = 'b2buser@test.com.' + System.currentTimeMillis(),
            Alias     = 'b2busr',
            TimeZoneSidKey     = 'Asia/Kolkata',
            LocaleSidKey       = 'en_US',
            EmailEncodingKey   = 'UTF-8',
            LanguageLocaleKey  = 'en_US',
            ProfileId          = b2bProfile.Id,
            UserRoleId         = nonRestrictedRole.Id
        );
        insert b2bUser;

        System.runAs(b2bUser) {
            Test.startTest();
            List<User> teamMembers = TeamViewerController.getTeamMembers();
            Test.stopTest();

            System.assertNotEquals(null, teamMembers, 'Result should not be null for B2B user');
            // Optional assertion: all returned users have B2B in profile name
            for (User u : teamMembers) {
                System.assert(
                    u.Profile != null && u.Profile.Name.contains('B2B'),
                    'Expected B2B profile user, but found: ' +
                    (u.Profile == null ? null : u.Profile.Name)
                );
            }
        }
    }

    // ---------- New test: covers B2C branch ----------
    @IsTest
    static void testGetTeamMembers_B2C() {
        Profile b2cProfile = getProfileByType('B2C');
        if (b2cProfile == null) {
            System.debug('No B2C profile found – skipping B2C branch coverage');
            return;
        }

        UserRole nonRestrictedRole = [
            SELECT Id, Name
            FROM UserRole
            WHERE Name = 'Regional Manager'
            LIMIT 1
        ];

        User b2cUser = new User(
            FirstName = 'B2C',
            LastName  = 'User',
            Email     = 'b2cuser@test.com',
            Username  = 'b2cuser@test.com.' + System.currentTimeMillis(),
            Alias     = 'b2cusr',
            TimeZoneSidKey     = 'Asia/Kolkata',
            LocaleSidKey       = 'en_US',
            EmailEncodingKey   = 'UTF-8',
            LanguageLocaleKey  = 'en_US',
            ProfileId          = b2cProfile.Id,
            UserRoleId         = nonRestrictedRole.Id
        );
        insert b2cUser;

        System.runAs(b2cUser) {
            Test.startTest();
            List<User> teamMembers = TeamViewerController.getTeamMembers();
            Test.stopTest();

            System.assertNotEquals(null, teamMembers, 'Result should not be null for B2C user');
            for (User u : teamMembers) {
                System.assert(
                    u.Profile != null && u.Profile.Name.contains('B2C'),
                    'Expected B2C profile user, but found: ' +
                    (u.Profile == null ? null : u.Profile.Name)
                );
            }
        }
    }
}