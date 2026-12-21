@IsTest
private class LeadAgentTest {

    // Monday, 2 March 2026, 08:00 UTC
    private static final Datetime NOW = Datetime.newInstanceGmt(2026, 3, 2, 8, 0, 0);

    /** The running user plays the rep: a Lead owned by the agent goes to the fallback rep. */
    private static void prepare() {
        AgentSettings.testSettings = new Agent_Settings__mdt(
            Fallback_Rep_Username__c = UserInfo.getUserName());
        RepCalendar.testNow = NOW;
        LeadScorer.rules = new List<Lead_Score_Rule__mdt>{
            rule('Budget from 20,000', 'Budget', 20000, null, 40),
            rule('Budget below 20,000', 'Budget', null, 20000, 10),
            rule('Starts within 3 months', 'Timeline (months)', 0, 3, 30),
            rule('Decision maker', 'Decision maker', 1, null, 30),
            rule('Very small company', 'Employees', 0, 5, -20)
        };
    }

    private static Lead_Score_Rule__mdt rule(
        String label, String criterion, Decimal lower, Decimal upper, Decimal points
    ) {
        return new Lead_Score_Rule__mdt(
            Reason__c = label, Criterion__c = criterion, From__c = lower, To__c = upper, Points__c = points);
    }

    private static QualifyLeadAction.Request visitor(String email, Decimal budget, Boolean isDecisionMaker) {
        QualifyLeadAction.Request item = new QualifyLeadAction.Request();
        item.firstName = 'Anna';
        item.lastName = 'Kowalska';
        item.email = email;
        item.company = 'Globex';
        item.budget = budget;
        item.timelineMonths = 1;
        item.isDecisionMaker = isDecisionMaker;
        item.need = 'Service Cloud rollout';
        return item;
    }

    private static Lead createLead(String email) {
        Lead record = new Lead(LastName = 'Original', Company = 'Original Ltd', Email = email);
        insert record;
        return record;
    }

    private static User currentUser() {
        return [SELECT Id, Name, TimeZoneSidKey FROM User WHERE Id = :UserInfo.getUserId()];
    }

    private static FindMeetingSlotsAction.Result findSlots(Id leadId, String email, String zone) {
        FindMeetingSlotsAction.Request item = new FindMeetingSlotsAction.Request();
        item.leadId = leadId;
        item.email = email;
        item.timeZone = zone;
        return FindMeetingSlotsAction.find(new List<FindMeetingSlotsAction.Request>{ item })[0];
    }

    private static BookMeetingAction.Result book(Id leadId, String email, String slot) {
        BookMeetingAction.Request item = new BookMeetingAction.Request();
        item.leadId = leadId;
        item.email = email;
        item.slot = slot;
        item.topic = 'Service Cloud';
        return BookMeetingAction.book(new List<BookMeetingAction.Request>{ item })[0];
    }

    @IsTest
    static void scoresByRulesAndSkipsUnknownAnswers() {
        prepare();
        LeadScorer.Answers answers = new LeadScorer.Answers();
        Assert.areEqual(0, LeadScorer.score(answers).points, 'Unknown answers give no points');

        answers.budget = 20000;
        answers.timelineMonths = 3;
        LeadScorer.Score score = LeadScorer.score(answers);
        Assert.areEqual(40, score.points, 'From is included, To is not');
        Assert.areEqual('Warm', score.rating);

        answers.timelineMonths = 0;
        answers.isDecisionMaker = true;
        answers.employees = 3;
        score = LeadScorer.score(answers);
        Assert.areEqual(80, score.points);
        Assert.areEqual('Hot', score.rating);
        Assert.isTrue(score.reasons.contains('Very small company (-20)'), String.join(score.reasons, ', '));
    }

    @IsTest
    static void createsLeadWithScore() {
        prepare();
        Test.startTest();
        QualifyLeadAction.Result result = QualifyLeadAction.qualify(new List<QualifyLeadAction.Request>{
            visitor(' Anna@Globex.example ', 50000, true)
        })[0];
        Test.stopTest();

        Assert.isNull(result.errorMessage);
        Assert.areEqual('Hot', result.rating);
        Assert.isTrue(result.offerMeeting);
        Lead saved = [
            SELECT Email, Qualification_Score__c, Qualification_Notes__c FROM Lead WHERE Id = :result.leadId
        ];
        Assert.areEqual('anna@globex.example', saved.Email);
        Assert.areEqual(100, saved.Qualification_Score__c);
        Assert.isTrue(saved.Qualification_Notes__c.contains('Budget from 20,000 (+40)'));
    }

    @IsTest
    static void existingLeadKeepsItsContactDetails() {
        prepare();
        Lead original = createLead('anna@globex.example');

        Test.startTest();
        QualifyLeadAction.Result result = QualifyLeadAction.qualify(new List<QualifyLeadAction.Request>{
            visitor('anna@globex.example', 1000, false)
        })[0];
        Test.stopTest();

        Assert.areEqual(original.Id, result.leadId);
        Lead saved = [SELECT LastName, Company, Rating FROM Lead WHERE Id = :original.Id];
        Assert.areEqual('Original', saved.LastName);
        Assert.areEqual('Original Ltd', saved.Company);
        Assert.areEqual(result.rating, saved.Rating);
    }

    @IsTest
    static void invalidVisitorGetsAnInstructionForTheAgent() {
        prepare();
        QualifyLeadAction.Request noCompany = visitor('a@b.example', null, null);
        noCompany.company = '';
        List<QualifyLeadAction.Result> results = QualifyLeadAction.qualify(new List<QualifyLeadAction.Request>{
            visitor('not an email', null, null), noCompany
        });
        Assert.isTrue(results[0].errorMessage.contains('email'));
        Assert.isTrue(results[1].errorMessage.contains('company'));
        Assert.areEqual(0, [SELECT COUNT() FROM Lead]);
    }

    @IsTest
    static void qualifiesTwoHundredLeadsInOneTransaction() {
        prepare();
        List<QualifyLeadAction.Request> requests = new List<QualifyLeadAction.Request>();
        for (Integer i = 0; i < 200; i++) {
            requests.add(visitor('visitor' + i + '@globex.example', 50000, true));
        }
        Test.startTest();
        List<QualifyLeadAction.Result> results = QualifyLeadAction.qualify(requests);
        Test.stopTest();
        Assert.areEqual(200, results.size());
        Assert.areEqual(200, [SELECT COUNT() FROM Lead WHERE Rating = 'Hot']);
    }

    @IsTest
    static void leadIdAloneOpensNothing() {
        prepare();
        Lead record = createLead('anna@globex.example');
        Assert.isTrue(findSlots(record.Id, 'other@globex.example', 'UTC').errorMessage.contains('Qualify Lead'));
        Assert.isFalse(book(record.Id, 'other@globex.example', '2026-03-03T09:00:00Z').booked);

        RequestCallbackAction.Request item = new RequestCallbackAction.Request();
        item.leadId = record.Id;
        item.email = 'other@globex.example';
        item.summary = 'Injected text';
        Assert.isFalse(RequestCallbackAction.create(new List<RequestCallbackAction.Request>{ item })[0].created);
        Assert.areEqual(0, [SELECT COUNT() FROM Task]);
    }

    @IsTest
    static void offersFreeTimesAndBooksOnlyOnce() {
        prepare();
        Lead record = createLead('anna@globex.example');

        Test.startTest();
        FindMeetingSlotsAction.Result slots = findSlots(record.Id, 'anna@globex.example', 'America/New_York');
        Assert.isNull(slots.errorMessage);
        Assert.areEqual(4, slots.values.size());
        Assert.areEqual(4, slots.labels.size());

        Assert.isTrue(book(record.Id, 'anna@globex.example', slots.values[0]).booked);
        BookMeetingAction.Result second = book(record.Id, 'anna@globex.example', slots.values[0]);
        Test.stopTest();

        Assert.isFalse(second.booked);
        Assert.isTrue(second.errorMessage.contains('just taken'));
        Event meeting = [SELECT WhoId, Subject, DurationInMinutes FROM Event];
        Assert.areEqual(record.Id, meeting.WhoId);
        Assert.areEqual('Intro call: Service Cloud', meeting.Subject);
        Assert.areEqual(30, meeting.DurationInMinutes);
    }

    @IsTest
    static void refusesTimesOutsideTheCalendar() {
        prepare();
        Lead record = createLead('anna@globex.example');
        // A Sunday, and a value the agent made up.
        Assert.isFalse(book(record.Id, 'anna@globex.example', '2026-03-08T10:00:00Z').booked);
        Assert.isFalse(book(record.Id, 'anna@globex.example', 'tomorrow at ten').booked);
        Assert.isNotNull(findSlots(record.Id, 'anna@globex.example', 'Mars/Olympus').errorMessage);
        Assert.areEqual(0, [SELECT COUNT() FROM Event]);
    }

    @IsTest
    static void respectsWorkingHoursAcrossClockChange() {
        // New York moves its clocks on Sunday, 8 March 2026: 09:00 is 14:00 UTC before and 13:00 UTC after.
        RepCalendar.testNow = NOW;
        User rep = currentUser();
        rep.TimeZoneSidKey = 'America/New_York';
        Set<Datetime> starts = new Set<Datetime>(new RepCalendar(rep).findFreeStarts());

        Assert.isTrue(starts.contains(Datetime.newInstanceGmt(2026, 3, 6, 14, 0, 0)), 'Friday 09:00');
        Assert.isFalse(starts.contains(Datetime.newInstanceGmt(2026, 3, 6, 13, 30, 0)), 'Friday 08:30');
        Assert.isFalse(starts.contains(Datetime.newInstanceGmt(2026, 3, 7, 15, 0, 0)), 'Saturday');
        Assert.isTrue(starts.contains(Datetime.newInstanceGmt(2026, 3, 9, 13, 0, 0)), 'Monday 09:00');
        Assert.isFalse(starts.contains(Datetime.newInstanceGmt(2026, 3, 9, 21, 0, 0)), 'Monday 17:00');
    }

    @IsTest
    static void busyAndAllDayEventsBlockSlots() {
        RepCalendar.testNow = NOW;
        User rep = currentUser();
        rep.TimeZoneSidKey = 'America/New_York';
        insert new List<Event>{
            new Event(OwnerId = rep.Id, Subject = 'Private', ShowAs = 'Busy',
                StartDateTime = Datetime.newInstanceGmt(2026, 3, 3, 14, 15, 0),
                EndDateTime = Datetime.newInstanceGmt(2026, 3, 3, 14, 45, 0)),
            new Event(OwnerId = rep.Id, Subject = 'Holiday', ShowAs = 'OutOfOffice', IsAllDayEvent = true,
                ActivityDate = Date.newInstance(2026, 3, 4), DurationInMinutes = 1440)
        };
        Set<Datetime> starts = new Set<Datetime>(new RepCalendar(rep).findFreeStarts());

        Assert.isFalse(starts.contains(Datetime.newInstanceGmt(2026, 3, 3, 14, 0, 0)), 'Overlaps the start');
        Assert.isFalse(starts.contains(Datetime.newInstanceGmt(2026, 3, 3, 14, 30, 0)), 'Overlaps the end');
        Assert.isTrue(starts.contains(Datetime.newInstanceGmt(2026, 3, 3, 15, 0, 0)), 'Free again');
        Assert.isFalse(starts.contains(Datetime.newInstanceGmt(2026, 3, 4, 16, 0, 0)), 'All-day event');
        Assert.isTrue(starts.contains(Datetime.newInstanceGmt(2026, 3, 5, 16, 0, 0)), 'Next day');
    }

    @IsTest
    static void callbackCreatesTaskForTheRep() {
        prepare();
        Lead record = createLead('anna@globex.example');
        RequestCallbackAction.Request item = new RequestCallbackAction.Request();
        item.leadId = record.Id;
        item.email = 'anna@globex.example';
        item.summary = 'Asked about data residency. Not answered.';
        item.urgent = true;

        Test.startTest();
        Assert.isTrue(RequestCallbackAction.create(new List<RequestCallbackAction.Request>{ item })[0].created);
        Test.stopTest();

        Task saved = [SELECT WhoId, Priority, Description, OwnerId FROM Task];
        Assert.areEqual(record.Id, saved.WhoId);
        Assert.areEqual('High', saved.Priority);
        Assert.areEqual(UserInfo.getUserId(), saved.OwnerId);
    }
}
