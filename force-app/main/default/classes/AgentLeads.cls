/**
 * AgentLeads
 *
 * Finds Leads on behalf of a website visitor who is talking to the agent.
 *
 * Runs without sharing, because the agent user cannot see Leads owned by the sales team.
 * For that reason it returns only the Id and owner, and later actions must provide
 * the Lead Id together with the matching email. An Id alone, guessed or injected
 * into the conversation, opens nothing.
 */
public without sharing class AgentLeads {

    public static Map<String, Id> findOpenByEmail(Set<String> emails) {
        Map<String, Id> idByEmail = new Map<String, Id>();
        for (Lead record : [
            SELECT Id, Email FROM Lead
             WHERE Email IN :emails AND IsConverted = false
             ORDER BY CreatedDate DESC
        ]) {
            String email = record.Email.toLowerCase();
            if (!idByEmail.containsKey(email)) {
                idByEmail.put(email, record.Id);
            }
        }
        return idByEmail;
    }

    /** Returns null unless the Id and the email belong together. */
    public static Lead verify(Id leadId, String email) {
        if (leadId == null || leadId.getSObjectType() != Lead.SObjectType || String.isBlank(email)) {
            return null;
        }
        List<Lead> matches = [
            SELECT Id, OwnerId FROM Lead
             WHERE Id = :leadId AND Email = :email.trim() AND IsConverted = false
        ];
        return matches.isEmpty() ? null : matches[0];
    }

    /** Updates the score only. Contact details of an existing Lead are never overwritten by a visitor. */
    public static void saveScores(List<Lead> scores) {
        List<Lead> updates = new List<Lead>();
        for (Lead item : scores) {
            updates.add(new Lead(
                Id = item.Id,
                Rating = item.Rating,
                Qualification_Score__c = item.Qualification_Score__c,
                Qualification_Notes__c = item.Qualification_Notes__c
            ));
        }
        update updates;
    }

    /** The Lead owner, or the fallback rep when the Lead belongs to a queue or to the agent itself. */
    public static User findRep(Lead record) {
        Id ownerId = record.OwnerId;
        String fallbackUsername = AgentSettings.fallbackUsername();
        User fallbackRep;
        for (User candidate : [
            SELECT Id, Name, Username, TimeZoneSidKey FROM User
             WHERE IsActive = true AND (Id = :ownerId OR Username = :fallbackUsername)
        ]) {
            if (candidate.Id == ownerId && ownerId != UserInfo.getUserId()) {
                return candidate;
            }
            if (candidate.Username == fallbackUsername) {
                fallbackRep = candidate;
            }
        }
        return fallbackRep;
    }
}
