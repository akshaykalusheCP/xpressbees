public without sharing class TeamViewerController {
    @AuraEnabled(cacheable=true)
    public static List<User> getTeamMembers() {
        Id currentUserId = UserInfo.getUserId();

        // Get current user's profile name
        User currentUser = [
            SELECT Id, Profile.Name
            FROM User
            WHERE Id = :currentUserId
            LIMIT 1
        ];

        String profileType; // will be 'B2B' or 'B2C'

        if (currentUser.Profile != null && String.isNotBlank(currentUser.Profile.Name)) {
            String profileNameLower = currentUser.Profile.Name.toLowerCase();

            if (profileNameLower.contains('b2b')) {
                profileType = 'B2B';
            } else if (profileNameLower.contains('b2c')) {
                profileType = 'B2C';
            }
        }

        List<String> excludeNames = new List<String>{
            'Insights Integration',
            'Platform Integration User',
            'Integration User',
            'Security User'
        };

        // If current user is NOT B2B/B2C, keep old behavior (no profile filter)
        if (profileType == null) {
            return [
                SELECT Id, Name, Email, UserRole.Name, Profile.Name
                FROM User
                WHERE IsActive = true 
                AND UserType NOT IN ('Guest', 'AutomatedProcess', 'Integration') 
                AND Name NOT IN :excludeNames
                AND UserRoleId NOT IN (
                    SELECT Id FROM UserRole 
                    WHERE Name LIKE '%l1%' 
                    OR Name LIKE '%l2%' 
                    OR Name LIKE '%l3%' 
                    OR Name LIKE '%l4%'
                )
            ];
        }

        // If current user is B2B/B2C, filter users by same profile type
        String likePattern = '%' + profileType + '%';

        return [
            SELECT Id, Name, Email, UserRole.Name, Profile.Name
            FROM User
            WHERE IsActive = true 
            AND UserType NOT IN ('Guest', 'AutomatedProcess', 'Integration') 
            AND Name NOT IN :excludeNames
            AND UserRoleId NOT IN (
                SELECT Id FROM UserRole 
                WHERE Name LIKE '%l1%' 
                OR Name LIKE '%l2%' 
                OR Name LIKE '%l3%' 
                OR Name LIKE '%l4%'
            )
            AND Profile.Name LIKE :likePattern
        ];
    }
}