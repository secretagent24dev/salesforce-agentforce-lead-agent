/**
 * RepCalendar
 *
 * Finds free 30-minute slots in a rep's Salesforce calendar and books them.
 *
 * Runs without sharing, because the agent user cannot see the rep's events.
 * It exposes only free start times: no subjects, names or reasons.
 */
public without sharing class RepCalendar {

    private static final Integer SLOT_MINUTES = 30;
    private static final Integer FIRST_HOUR = 9;
    private static final Integer LAST_HOUR = 17;
    private static final Integer DAYS_AHEAD = 10;
    private static final Integer NOTICE_HOURS = 2;

    private User rep;
    private TimeZone repZone;

    /** Tests set this, so they always run at the same moment. */
    @TestVisible
    private static Datetime testNow;

    public RepCalendar(User rep) {
        this.rep = rep;
        this.repZone = TimeZone.getTimeZone(rep.TimeZoneSidKey);
    }

    /** All free starts on working days during the next days, earliest first. */
    public List<Datetime> findFreeStarts() {
        Datetime earliest = currentTime().addHours(NOTICE_HOURS);
        Date firstDay = localDate(currentTime());
        List<Event> busy = loadEvents(firstDay);

        List<Datetime> free = new List<Datetime>();
        for (Integer day = 0; day <= DAYS_AHEAD; day++) {
            Date candidateDay = firstDay.addDays(day);
            if (isWeekend(candidateDay)) {
                continue;
            }
            for (Integer minute = FIRST_HOUR * 60; minute < LAST_HOUR * 60; minute += SLOT_MINUTES) {
                Datetime start = toUtc(candidateDay, minute);
                if (start >= earliest && isFree(start, candidateDay, busy)) {
                    free.add(start);
                }
            }
        }
        return free;
    }

    /** Books the slot if it is still free. Returns the Event Id, or null when the slot is gone. */
    public Id book(Datetime start, Id leadId, String subject) {
        // Locks the rep, so two visitors cannot take the same slot at the same moment.
        List<User> locked = [SELECT Id FROM User WHERE Id = :rep.Id FOR UPDATE];
        if (locked.isEmpty() || !new Set<Datetime>(findFreeStarts()).contains(start)) {
            return null;
        }
        Event meeting = new Event(
            OwnerId = rep.Id,
            WhoId = leadId,
            Subject = subject.left(255),
            StartDateTime = start,
            EndDateTime = start.addMinutes(SLOT_MINUTES),
            ShowAs = 'Busy'
        );
        insert meeting;
        return meeting.Id;
    }

    private List<Event> loadEvents(Date firstDay) {
        Datetime rangeStart = toUtc(firstDay, 0).addDays(-1);
        Datetime rangeEnd = toUtc(firstDay.addDays(DAYS_AHEAD + 2), 0);
        return [
            SELECT StartDateTime, EndDateTime, IsAllDayEvent
              FROM Event
             WHERE OwnerId = :rep.Id AND ShowAs != 'Free' AND IsRecurrence = false
               AND StartDateTime < :rangeEnd AND EndDateTime >= :rangeStart
        ];
    }

    private Boolean isFree(Datetime start, Date day, List<Event> busy) {
        Datetime finish = start.addMinutes(SLOT_MINUTES);
        for (Event item : busy) {
            if (item.IsAllDayEvent) {
                // All-day events have no time zone: Salesforce stores them as midnight UTC.
                if (item.StartDateTime.dateGmt() <= day && item.EndDateTime.dateGmt() >= day) {
                    return false;
                }
            } else if (item.StartDateTime < finish && item.EndDateTime > start) {
                return false;
            }
        }
        return true;
    }

    /** Converts a local time of the rep to UTC. The second pass is needed around clock changes. */
    private Datetime toUtc(Date day, Integer minuteOfDay) {
        Datetime local = Datetime.newInstanceGmt(day, Time.newInstance(0, 0, 0, 0)).addMinutes(minuteOfDay);
        Datetime guess = local.addSeconds(-repZone.getOffset(local) / 1000);
        return local.addSeconds(-repZone.getOffset(guess) / 1000);
    }

    private Date localDate(Datetime moment) {
        return moment.addSeconds(repZone.getOffset(moment) / 1000).dateGmt();
    }

    private static Boolean isWeekend(Date day) {
        // 1 January 1900 was a Monday. This does not depend on the user's locale.
        return Math.mod(Date.newInstance(1900, 1, 1).daysBetween(day), 7) >= 5;
    }

    private static Datetime currentTime() {
        return testNow == null ? Datetime.now() : testNow;
    }
}
