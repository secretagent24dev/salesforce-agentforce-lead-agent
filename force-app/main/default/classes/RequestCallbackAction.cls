/**
 * RequestCallbackAction
 *
 * Agent action "Request Call Back": hands the conversation to a person as a Task.
 */
public with sharing class RequestCallbackAction {

    public class Request {
        @InvocableVariable(required=true label='Lead Id' description='Lead Id returned by Qualify Lead')
        public Id leadId;

        @InvocableVariable(required=true label='Email' description='Email the visitor gave earlier')
        public String email;

        @InvocableVariable(
            required=true
            label='Summary'
            description='What the visitor asked, what was answered and what is still open. Facts only.')
        public String summary;

        @InvocableVariable(label='Urgent' description='True if the visitor asked for an answer today')
        public Boolean urgent;
    }

    public class Result {
        @InvocableVariable(label='Created')
        public Boolean created = false;

        @InvocableVariable(label='Error message')
        public String errorMessage;
    }

    @InvocableMethod(
        label='Request Call Back'
        description='Asks a sales rep to contact the visitor. Use when the visitor wants a person or no slot fits.'
        category='Lead Agent'
    )
    public static List<Result> create(List<Request> requests) {
        List<Result> results = new List<Result>();
        List<Task> tasks = new List<Task>();
        for (Request item : requests) {
            Result result = new Result();
            results.add(result);
            Lead record = AgentLeads.verify(item.leadId, item.email);
            User rep = record == null ? null : AgentLeads.findRep(record);
            if (rep == null) {
                result.errorMessage = record == null
                    ? 'Run Qualify Lead first, then use the Lead Id and email from that step.'
                    : 'No sales rep is configured. Give the visitor the contact email from the website.';
                continue;
            }
            tasks.add(new Task(
                OwnerId = rep.Id,
                WhoId = record.Id,
                Subject = 'Call back: website visitor',
                Description = item.summary.left(4000),
                ActivityDate = Date.today().addDays(item.urgent == true ? 0 : 1),
                Priority = item.urgent == true ? 'High' : 'Normal'
            ));
            result.created = true;
        }
        new TaskWriter().save(tasks);
        return results;
    }

    /** The agent user has no access to Leads owned by reps, so it cannot link a Task in user mode. */
    private without sharing class TaskWriter {
        private void save(List<Task> tasks) {
            insert tasks;
        }
    }
}
