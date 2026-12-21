/**
 * FindMeetingSlotsAction
 *
 * Agent action "Find Meeting Slots": offers a few free times in the visitor's time zone.
 */
public with sharing class FindMeetingSlotsAction {

    private static final Integer MAX_SLOTS = 4;
    private static final Integer MAX_PER_DAY = 2;

    public class Request {
        @InvocableVariable(required=true label='Lead Id' description='Lead Id returned by Qualify Lead')
        public Id leadId;

        @InvocableVariable(required=true label='Email' description='Email the visitor gave earlier')
        public String email;

        @InvocableVariable(
            required=true
            label='Visitor time zone'
            description='IANA time zone, for example Europe/Paris or America/New_York. Ask for the city if unknown.')
        public String timeZone;
    }

    public class Result {
        @InvocableVariable(label='Slots for the visitor' description='Times to show, in the visitor\'s time zone')
        public List<String> labels = new List<String>();

        @InvocableVariable(label='Slot values' description='Internal. Same order. Pass one to Book Meeting unchanged.')
        public List<String> values = new List<String>();

        @InvocableVariable(label='Error message')
        public String errorMessage;
    }

    @InvocableMethod(
        label='Find Meeting Slots'
        description='Returns up to four free meeting times with the sales rep, in the visitor time zone.'
        category='Lead Agent'
    )
    public static List<Result> find(List<Request> requests) {
        // Agents call an action once per turn, so each request may run its own queries.
        List<Result> results = new List<Result>();
        for (Request item : requests) {
            results.add(findOne(item));
        }
        return results;
    }

    private static Result findOne(Request item) {
        Result result = new Result();
        Lead record = AgentLeads.verify(item.leadId, item.email);
        if (record == null) {
            result.errorMessage = 'Run Qualify Lead first, then use the Lead Id and email from that step.';
            return result;
        }
        if (!isTimeZone(item.timeZone)) {
            result.errorMessage = 'Unknown time zone. Ask the visitor which city they are in.';
            return result;
        }
        User rep = AgentLeads.findRep(record);
        if (rep == null) {
            result.errorMessage = 'No sales rep is available for booking. Offer a call back instead.';
            return result;
        }

        Map<String, Integer> countByDay = new Map<String, Integer>();
        for (Datetime start : new RepCalendar(rep).findFreeStarts()) {
            String day = start.format('yyyy-MM-dd', item.timeZone);
            Integer count = countByDay.containsKey(day) ? countByDay.get(day) : 0;
            if (count == MAX_PER_DAY) {
                continue;
            }
            countByDay.put(day, count + 1);
            result.labels.add(start.format('EEEE, d MMMM, HH:mm', item.timeZone));
            result.values.add(start.formatGmt('yyyy-MM-dd\'T\'HH:mm:ss\'Z\''));
            if (result.values.size() == MAX_SLOTS) {
                break;
            }
        }
        if (result.values.isEmpty()) {
            result.errorMessage = 'No free times in the next days. Offer a call back instead.';
        }
        return result;
    }

    /** Apex silently falls back to GMT for unknown names, which would show wrong times. */
    private static Boolean isTimeZone(String name) {
        if (String.isBlank(name)) {
            return false;
        }
        return new Set<String>{ 'GMT', 'UTC' }.contains(name) || TimeZone.getTimeZone(name).getID() == name;
    }
}
