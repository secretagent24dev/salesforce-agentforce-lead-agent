# Agentforce Lead Agent (Apex actions)

Four Apex actions for an **Agentforce** agent that talks to website visitors: it qualifies them, offers real free times from the rep's calendar, books the meeting, or hands over to a person.

**📖 Step-by-step guide:** [Agentforce Lead Agent: Apex Actions to Qualify and Book Meetings](https://secretagent24.com/agentforce-lead-agent-apex-actions)

Included:

- **`QualifyLeadAction`**: saves the visitor as a Lead and scores the answers with rules an admin can edit.
- **`FindMeetingSlotsAction`**: free 30-minute times in the visitor's time zone, from the rep's Salesforce calendar.
- **`BookMeetingAction`**: books the chosen time, if it is still free.
- **`RequestCallbackAction`**: creates a Task with a summary for the rep.
- **[Agent instructions](docs/agent-setup.md)** to paste into Agentforce Builder, and **[test conversations](docs/test-conversations.md)**.
- **Unit tests**, including clock changes, double booking and made-up record Ids.

## How it works

```
Visitor ◄──► Agentforce agent ──► Qualify Lead ──► Hot or Warm ──► Find Meeting Slots ──► Book Meeting ──► Event
                                       │                                    │
                                       ▼                                    └── no slot fits, or wants a person
                             Lead + score + reasons                                        ▼
                             (Lead_Score_Rule__mdt)                              Request Call Back ──► Task
```

**The language model talks. Apex decides.** The model never calculates a score, invents a free time or chooses who gets the meeting.

## Guardrails

- **A Lead Id alone opens nothing.** Every action also needs the matching email, so an Id that is guessed or injected into the chat is useless.
- **Nothing about existing Leads is revealed.** A returning visitor gets the same answers as a new one, and cannot overwrite the saved contact details.
- **Only offered times can be booked.** The calendar is checked again at booking time, with a lock against double booking.
- **The calendar stays private.** Only free start times leave `RepCalendar`, never subjects or names.
- **Errors are instructions.** *"This time was just taken. Run Find Meeting Slots again."* tells the agent what to do next.

## Setup

### 1. Deploy

```bash
sf org login web --alias my-org
sf project deploy start --target-org my-org
```

Assign the **Lead Agent User** permission set to the user your agent runs as.

### 2. Choose the fallback rep

Setup → **Custom Metadata Types** → **Agent Settings** → **Manage Records** → **New**: name `Default`, and the username of the rep who gets meetings when a Lead belongs to a queue. Active Lead assignment rules are used for new Leads.

### 3. Adjust the scoring

Setup → **Custom Metadata Types** → **Lead Score Rule**. The example rules:

| Rule | Points |
| --- | --- |
| Budget 50,000 or more / 10,000 to 50,000 / below 10,000 | 35 / 20 / 5 |
| Starts within 3 months / in 3 to 6 months | 30 / 15 |
| 200 employees or more / 20 to 200 | 15 / 10 |
| Decision maker | 20 |

70 and more is Hot, 40 and more is Warm. The reasons are saved on the Lead, so sales can see why.

### 4. Build the agent

Follow **[docs/agent-setup.md](docs/agent-setup.md)**, then try the **[test conversations](docs/test-conversations.md)**.

## Run the tests

```bash
sf apex run test --class-names LeadAgentTest --result-format human --code-coverage --target-org my-org
```

## Notes

- Working hours are 9:00 to 17:00, Monday to Friday, in the rep's time zone. Change the constants in `RepCalendar`.
- The calendar is the Salesforce calendar. If your reps use Google or Outlook, sync events first, for example with Einstein Activity Capture, and check that they are stored as Events.
- Booking creates an Event in Salesforce. Add a record-triggered Flow to send an invitation email.
- Prefer to build the agent loop yourself? See [salesforce-claude-agent](https://github.com/secretagent24dev/salesforce-claude-agent).

## License

MIT. See [LICENSE](LICENSE).

---

Built by **[Secret Agent 24](https://secretagent24.com)**: Salesforce consulting, Agentforce and AI integrations.

- 📖 Guide: [Agentforce Lead Agent: Apex Actions to Qualify and Book Meetings](https://secretagent24.com/agentforce-lead-agent-apex-actions)
- 🛠️ Need this built for your org? [Agentforce implementation](https://secretagent24.com/agentforce-implementation)
- 📚 More: [all Salesforce guides](https://secretagent24.com/guides)

*Salesforce and Agentforce are trademarks of Salesforce, Inc. This project is independent and not affiliated with these companies.*
