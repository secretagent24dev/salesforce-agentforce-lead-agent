/**
 * LeadScorer
 *
 * Scores a lead with rules an admin can edit (Lead_Score_Rule__mdt), not with the language model.
 * The agent collects the answers. The same answers always give the same score, and every point
 * can be explained.
 */
public with sharing class LeadScorer {

    public class Answers {
        public Decimal budget;
        public Decimal timelineMonths;
        public Decimal employees;
        public Boolean isDecisionMaker;
    }

    public class Score {
        public Integer points = 0;
        public String rating;
        public List<String> reasons = new List<String>();
    }

    private static final Integer HOT_FROM = 70;
    private static final Integer WARM_FROM = 40;

    /** Tests set this, so they never depend on the rules configured in the org. */
    @TestVisible
    private static List<Lead_Score_Rule__mdt> rules {
        get {
            if (rules == null) {
                rules = Lead_Score_Rule__mdt.getAll().values();
            }
            return rules;
        }
        set;
    }

    public static Score score(Answers answers) {
        Map<String, Decimal> valueByCriterion = new Map<String, Decimal>{
            'Budget' => answers.budget,
            'Timeline (months)' => answers.timelineMonths,
            'Employees' => answers.employees,
            'Decision maker' => answers.isDecisionMaker == null ? null : (answers.isDecisionMaker ? 1 : 0)
        };

        Score result = new Score();
        for (Lead_Score_Rule__mdt rule : rules) {
            Decimal value = valueByCriterion.get(rule.Criterion__c);
            if (value == null || !isInRange(value, rule)) {
                continue;
            }
            result.points += rule.Points__c.intValue();
            result.reasons.add(rule.Reason__c + ' (' + (rule.Points__c > 0 ? '+' : '') + rule.Points__c.intValue() + ')');
        }
        result.points = Math.max(0, Math.min(100, result.points));
        result.rating = result.points >= HOT_FROM ? 'Hot' : (result.points >= WARM_FROM ? 'Warm' : 'Cold');
        return result;
    }

    /** From is included, To is not, so neighbouring ranges never overlap. */
    private static Boolean isInRange(Decimal value, Lead_Score_Rule__mdt rule) {
        return (rule.From__c == null || value >= rule.From__c) && (rule.To__c == null || value < rule.To__c);
    }
}
