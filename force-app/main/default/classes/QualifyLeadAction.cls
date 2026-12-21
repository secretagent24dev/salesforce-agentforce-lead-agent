/**
 * QualifyLeadAction
 *
 * Agent action "Qualify Lead": saves the visitor as a Lead and scores the answers.
 */
public with sharing class QualifyLeadAction {

    public class Request {
        @InvocableVariable(required=true label='Last name' description='Last name of the visitor')
        public String lastName;

        @InvocableVariable(label='First name' description='First name of the visitor')
        public String firstName;

        @InvocableVariable(required=true label='Email' description='Work email given by the visitor')
        public String email;

        @InvocableVariable(required=true label='Company' description='Company name given by the visitor')
        public String company;

        @InvocableVariable(label='Budget' description='Budget as a number, without currency. Leave empty if unknown.')
        public Decimal budget;

        @InvocableVariable(
            label='Timeline in months'
            description='Months until the visitor wants to start. 0 means now. Leave empty if unknown.')
        public Decimal timelineMonths;

        @InvocableVariable(label='Employees' description='Number of employees. Leave empty if unknown.')
        public Decimal employees;

        @InvocableVariable(
            label='Is decision maker'
            description='True only if the visitor said they make the buying decision. Leave empty if unknown.')
        public Boolean isDecisionMaker;

        @InvocableVariable(label='Need' description='What the visitor needs, in one or two sentences')
        public String need;
    }

    public class Result {
        @InvocableVariable(label='Lead Id' description='Internal. Pass it to other actions. Never show it.')
        public Id leadId;

        @InvocableVariable(label='Rating' description='Hot, Warm or Cold. Internal. Never show it to the visitor.')
        public String rating;

        @InvocableVariable(label='Offer meeting' description='True when the agent should offer a meeting')
        public Boolean offerMeeting = false;

        @InvocableVariable(label='Error message' description='Tells the agent what to ask the visitor to correct')
        public String errorMessage;
    }

    @InvocableMethod(
        label='Qualify Lead'
        description='Saves the visitor as a Lead and scores budget, timeline, company size and authority.'
        category='Lead Agent'
    )
    public static List<Result> qualify(List<Request> requests) {
        Set<String> emails = new Set<String>();
        for (Request item : requests) {
            if (isEmail(item.email)) {
                emails.add(item.email.trim().toLowerCase());
            }
        }
        Map<String, Id> existing = AgentLeads.findOpenByEmail(emails);

        List<Result> results = new List<Result>();
        Map<String, Lead> newLeads = new Map<String, Lead>();
        Map<Id, Lead> scoreUpdates = new Map<Id, Lead>();
        Map<Integer, String> emailByNewResult = new Map<Integer, String>();
        for (Request item : requests) {
            Result result = new Result();
            results.add(result);
            result.errorMessage = findProblem(item);
            if (result.errorMessage != null) {
                continue;
            }

            LeadScorer.Score score = LeadScorer.score(toAnswers(item));
            result.rating = score.rating;
            result.offerMeeting = score.rating != 'Cold';

            String email = item.email.trim().toLowerCase();
            Lead record = new Lead(
                Rating = score.rating,
                Qualification_Score__c = score.points,
                Qualification_Notes__c = buildNotes(item, score)
            );
            if (existing.containsKey(email)) {
                record.Id = existing.get(email);
                result.leadId = record.Id;
                scoreUpdates.put(record.Id, record);
            } else {
                record.FirstName = trim(item.firstName, 40);
                record.LastName = trim(item.lastName, 80);
                record.Company = trim(item.company, 255);
                record.Email = email;
                record.LeadSource = 'Web';
                newLeads.put(email, record);
                emailByNewResult.put(results.size() - 1, email);
            }
        }

        if (!newLeads.isEmpty()) {
            insertWithAssignment(newLeads.values());
            for (Integer index : emailByNewResult.keySet()) {
                results[index].leadId = newLeads.get(emailByNewResult.get(index)).Id;
            }
        }
        if (!scoreUpdates.isEmpty()) {
            AgentLeads.saveScores(scoreUpdates.values());
        }
        return results;
    }

    /** Active assignment rules decide which rep owns the new Lead. */
    private static void insertWithAssignment(List<Lead> leads) {
        Database.DMLOptions options = new Database.DMLOptions();
        options.AssignmentRuleHeader.useDefaultRule = true;
        options.OptAllOrNone = true;
        Database.insert(leads, options, AccessLevel.USER_MODE);
    }

    private static String findProblem(Request item) {
        if (String.isBlank(item.lastName) || String.isBlank(item.company)) {
            return 'Ask the visitor for their last name and company.';
        }
        if (!isEmail(item.email)) {
            return 'The email address is not valid. Ask the visitor to check it.';
        }
        return null;
    }

    private static Boolean isEmail(String value) {
        return value != null && Pattern.matches('[^@\\s]+@[^@\\s]+\\.[A-Za-z]{2,}', value.trim());
    }

    private static LeadScorer.Answers toAnswers(Request item) {
        LeadScorer.Answers answers = new LeadScorer.Answers();
        answers.budget = item.budget;
        answers.timelineMonths = item.timelineMonths;
        answers.employees = item.employees;
        answers.isDecisionMaker = item.isDecisionMaker;
        return answers;
    }

    private static String buildNotes(Request item, LeadScorer.Score score) {
        return 'Need: ' + (String.isBlank(item.need) ? 'not given' : item.need.left(1000))
            + '\nScore: ' + score.points
            + '\n' + String.join(score.reasons, '\n');
    }

    private static String trim(String value, Integer maxLength) {
        return value == null ? null : value.trim().left(maxLength);
    }
}
