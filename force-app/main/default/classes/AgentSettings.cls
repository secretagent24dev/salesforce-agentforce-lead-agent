/**
 * AgentSettings
 *
 * Reads the "Default" record of Agent_Settings__mdt.
 */
public with sharing class AgentSettings {

    @TestVisible
    private static Agent_Settings__mdt testSettings;

    /** Rep who gets the meeting when the Lead has no personal owner yet. Null when not configured. */
    public static String fallbackUsername() {
        Agent_Settings__mdt settings =
            testSettings != null ? testSettings : Agent_Settings__mdt.getInstance('Default');
        return settings == null || String.isBlank(settings.Fallback_Rep_Username__c)
            ? null : settings.Fallback_Rep_Username__c;
    }
}
