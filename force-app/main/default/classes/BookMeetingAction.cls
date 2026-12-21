/**
 * BookMeetingAction
 *
 * Agent action "Book Meeting": creates the calendar event if the slot is still free.
 */
public with sharing class BookMeetingAction {

    public class Request {
        @InvocableVariable(required=true label='Lead Id' description='Lead Id returned by Qualify Lead')
        public Id leadId;

        @InvocableVariable(required=true label='Email' description='Email the visitor gave earlier')
        public String email;

        @InvocableVariable(
            required=true
            label='Slot value'
            description='One of the slot values returned by Find Meeting Slots, unchanged')
        public String slot;

        @InvocableVariable(label='Topic' description='What the visitor wants to discuss, in a few words')
        public String topic;
    }

    public class Result {
        @InvocableVariable(label='Booked' description='Tell the visitor the meeting is booked only when this is true')
        public Boolean booked = false;

        @InvocableVariable(label='Rep name')
        public String repName;

        @InvocableVariable(label='Error message')
        public String errorMessage;
    }

    @InvocableMethod(
        label='Book Meeting'
        description='Books a meeting in the slot the visitor chose. Use only after the visitor confirmed the time.'
        category='Lead Agent'
    )
    public static List<Result> book(List<Request> requests) {
        // Agents call an action once per turn, so each request may run its own queries and DML.
        List<Result> results = new List<Result>();
        for (Request item : requests) {
            results.add(bookOne(item));
        }
        return results;
    }

    private static Result bookOne(Request item) {
        Result result = new Result();
        Lead record = AgentLeads.verify(item.leadId, item.email);
        if (record == null) {
            result.errorMessage = 'Run Qualify Lead first, then use the Lead Id and email from that step.';
            return result;
        }
        User rep = AgentLeads.findRep(record);
        Datetime start = parse(item.slot);
        if (rep == null || start == null) {
            result.errorMessage = 'Run Find Meeting Slots and pass one of its slot values unchanged.';
            return result;
        }

        String subject = 'Intro call' + (String.isBlank(item.topic) ? '' : ': ' + item.topic);
        if (new RepCalendar(rep).book(start, record.Id, subject) == null) {
            result.errorMessage = 'This time was just taken. Run Find Meeting Slots again.';
            return result;
        }
        result.booked = true;
        result.repName = rep.Name;
        return result;
    }

    private static Datetime parse(String slot) {
        try {
            return (Datetime) JSON.deserialize('"' + slot + '"', Datetime.class);
        } catch (Exception invalid) {
            return null;
        }
    }
}
