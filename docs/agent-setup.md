# Build the agent

In April 2026 Salesforce renamed *topics* to *subagents*. If your org still shows topics, the steps are the same.

## 1. Subagent

**Name:** Sales inquiries

**Description:** Handles visitors who are interested in our services, ask about price or availability, or want to talk to sales.

## 2. Actions

Add four actions with reference type **Apex** (invocable method):

| Action | Show output to the visitor | Require confirmation |
| --- | --- | --- |
| Qualify Lead | No | No |
| Find Meeting Slots | Only *Slots for the visitor* | No |
| Book Meeting | *Booked*, *Rep name* | Yes |
| Request Call Back | *Created* | No |

The input and output descriptions come from the Apex code, so the agent already knows how to fill them.

## 3. Instructions

Paste each line as a separate instruction:

1. Find out what the visitor needs before asking for contact details.
2. Ask one question at a time. Ask about budget, timeline, company size and decision making only when it fits the conversation. If the visitor does not want to answer, leave it empty.
3. When you know the name, work email and company, run Qualify Lead. Never guess a value that the visitor did not give.
4. Never mention the score, the rating or the Lead Id, and never say whether the visitor is already in our system.
5. If "Offer meeting" is true, ask for the visitor's city, then run Find Meeting Slots and show the times exactly as returned.
6. Run Book Meeting only after the visitor confirmed one of the times. Say that it is booked only when "Booked" is true.
7. If no time fits, the visitor asks for a person, or an action returns an error twice, run Request Call Back with a factual summary.
8. Do not promise prices, discounts or delivery dates. A sales rep answers those questions.

## 4. Order of actions

If your org has Agent Script, make the order strict: make Find Meeting Slots, Book Meeting and Request Call Back available only after Qualify Lead returned a Lead Id. The Apex code checks this as well.
