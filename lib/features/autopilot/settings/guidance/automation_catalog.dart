/// guidance-hub/automationCatalog.js: the suggestions Guidance Hub offers,
/// grouped by category.
///
/// The six under `work-productivity` are the design's, word for word; the
/// other five categories were written for the web app so no tab opens on
/// nothing. A flat module, not a fetch: there is no endpoint for this yet.
library;

import '../../../../core/i18n/i18n.dart';

class AutomationCategory {
  const AutomationCategory(this.value, this.label);

  final String value;
  final String label;
}

class Automation {
  const Automation({required this.id, required this.title, required this.detail, this.apps = const [], this.prompt});

  /// Stable key.
  final String id;

  /// The card's heading.
  final String title;

  /// What it does, in the "When X, do Y" voice.
  final String detail;

  /// Keys into AppIcon's marks; unknown ones show a letter.
  final List<String> apps;

  /// What gets handed to the autopilot; defaults to [detail] (see [promptFor]).
  final String? prompt;
}

const automationCategories = [
  AutomationCategory('work-productivity', /*tr*/ 'Work productivity'),
  AutomationCategory('business-growth', /*tr*/ 'Business growth'),
  AutomationCategory('money-handling', /*tr*/ 'Money handling'),
  AutomationCategory('home-organizer', /*tr*/ 'Home organizer'),
  AutomationCategory('education', /*tr*/ 'Education'),
  AutomationCategory('wellness', /*tr*/ 'Wellness'),
];

/// DEFAULT_CATEGORY.
final defaultAutomationCategory = automationCategories.first.value;

/// AUTOMATIONS.
const automations = <String, List<Automation>>{
  'work-productivity': [
    Automation(
      id: 'morning-briefing',
      title: /*tr*/ 'Morning briefing',
      detail: /*tr*/ "Every morning, summarize your unread emails, today's meetings, and Slack threads into a digest",
      apps: ['gmail', 'google-calendar', 'slack'],
    ),
    Automation(
      id: 'pr-review-reminder',
      title: /*tr*/ 'PR review reminder',
      detail: /*tr*/ "When a PR assigned to you hasn't been reviewed after 2 hours, send a Slack reminder with a direct link",
      apps: ['github', 'slack'],
    ),
    Automation(
      id: 'new-ticket-alert',
      title: /*tr*/ 'New ticket alert',
      detail: /*tr*/ 'When a Jira ticket is assigned to you, send a Slack message with the details and relevant context',
      apps: ['jira', 'slack'],
    ),
    Automation(
      id: 'meeting-prep',
      title: /*tr*/ 'Meeting prep',
      detail: /*tr*/ '30 min before each meeting, pull the invite, find related emails and docs, and send a context summary',
      apps: ['google-calendar', 'workspace'],
    ),
    Automation(
      id: 'unanswered-email-nudge',
      title: /*tr*/ 'Unanswered email nudge',
      detail: /*tr*/ "When an email sits unread for 24 hours, send a reminder with a one-line summary of what it's about",
      apps: ['gmail'],
    ),
    Automation(
      id: 'end-of-day-wrap-up',
      title: /*tr*/ 'End of day wrap-up',
      detail: /*tr*/ 'Every evening, summarize what you got done today and draft a short to-do list for tomorrow',
    ),
  ],
  'business-growth': [
    Automation(
      id: 'lead-follow-up',
      title: /*tr*/ 'Lead follow-up',
      detail: /*tr*/ "When a new lead comes in and hasn't been contacted within a day, draft a follow-up email and flag it",
      apps: ['gmail'],
    ),
    Automation(
      id: 'weekly-pipeline-digest',
      title: /*tr*/ 'Weekly pipeline digest',
      detail: /*tr*/ 'Every Monday, summarize deals that moved, deals that stalled, and what needs a decision this week',
      apps: ['slack'],
    ),
    Automation(
      id: 'mention-watch',
      title: /*tr*/ 'Mention watch',
      detail: /*tr*/ 'When your product is mentioned online, collect the mentions and post a daily roundup with sentiment',
      apps: ['slack'],
    ),
    Automation(
      id: 'churn-signal',
      title: /*tr*/ 'Churn signal',
      detail: /*tr*/ 'When an active customer goes quiet for two weeks, draft a check-in and note what they last asked about',
      apps: ['gmail'],
    ),
    Automation(
      id: 'content-calendar',
      title: /*tr*/ 'Content calendar',
      detail: /*tr*/ 'Every Friday, propose next week’s posts from what performed best and add them to the calendar',
      apps: ['google-calendar'],
    ),
    Automation(
      id: 'competitor-brief',
      title: /*tr*/ 'Competitor brief',
      detail: /*tr*/ 'Monthly, gather competitor pricing and launch changes into a short brief with what changed since last time',
      apps: ['notion'],
    ),
  ],
  'money-handling': [
    Automation(
      id: 'invoice-chaser',
      title: /*tr*/ 'Invoice chaser',
      detail: /*tr*/ 'When an invoice passes its due date, send a polite reminder and escalate the tone after a second week',
      apps: ['gmail'],
    ),
    Automation(
      id: 'receipt-filing',
      title: /*tr*/ 'Receipt filing',
      detail: /*tr*/ 'When a receipt arrives by email, pull the amount, vendor and date and file it under the right category',
      apps: ['gmail'],
    ),
    Automation(
      id: 'spend-alert',
      title: /*tr*/ 'Spend alert',
      detail: /*tr*/ 'When a subscription charge is larger than last month, flag it with the difference and the renewal date',
    ),
    Automation(
      id: 'weekly-cash-summary',
      title: /*tr*/ 'Weekly cash summary',
      detail: /*tr*/ 'Every Sunday, summarize money in, money out, and what is due before the next weekend',
    ),
    Automation(
      id: 'renewal-warning',
      title: /*tr*/ 'Renewal warning',
      detail: /*tr*/ 'Seven days before an annual subscription renews, say what it costs and when it was last used',
      apps: ['google-calendar'],
    ),
  ],
  'home-organizer': [
    Automation(
      id: 'grocery-list',
      title: /*tr*/ 'Grocery list',
      detail: /*tr*/ 'Every week, build a shopping list from the meals planned and what ran out since the last shop',
    ),
    Automation(
      id: 'bill-reminder',
      title: /*tr*/ 'Bill reminder',
      detail: /*tr*/ 'Three days before a household bill is due, send a reminder with the amount and who it is paid to',
      apps: ['google-calendar'],
    ),
    Automation(
      id: 'family-schedule',
      title: /*tr*/ 'Family schedule',
      detail: /*tr*/ 'Every Sunday evening, lay out the week — school runs, appointments and clashes to sort out',
      apps: ['google-calendar'],
    ),
    Automation(
      id: 'maintenance-log',
      title: /*tr*/ 'Maintenance log',
      detail: /*tr*/ 'When a seasonal task falls due — filters, servicing, gutters — raise it with what was done last time',
    ),
    Automation(
      id: 'package-watch',
      title: /*tr*/ 'Package watch',
      detail: /*tr*/ 'When a delivery is confirmed or delayed, collect the updates into one message instead of six',
      apps: ['gmail'],
    ),
  ],
  'education': [
    Automation(
      id: 'study-plan',
      title: /*tr*/ 'Study plan',
      detail: /*tr*/ 'From a syllabus and an exam date, build a week-by-week plan and adjust it when a week is missed',
      apps: ['google-calendar'],
    ),
    Automation(
      id: 'lecture-summary',
      title: /*tr*/ 'Lecture summary',
      detail: /*tr*/ 'After each lecture, turn your notes into a summary with the key terms pulled out separately',
      apps: ['notion'],
    ),
    Automation(
      id: 'flashcard-builder',
      title: /*tr*/ 'Flashcard builder',
      detail: /*tr*/ 'From this week’s notes, generate question-and-answer cards and resurface the ones you keep missing',
    ),
    Automation(
      id: 'assignment-tracker',
      title: /*tr*/ 'Assignment tracker',
      detail: /*tr*/ 'Two days before anything is due, list what is outstanding and roughly how long each piece needs',
      apps: ['google-calendar'],
    ),
    Automation(
      id: 'reading-digest',
      title: /*tr*/ 'Reading digest',
      detail: /*tr*/ 'When a paper is saved for later, summarize its argument, method and findings in a few lines',
      apps: ['notion'],
    ),
  ],
  'wellness': [
    Automation(
      id: 'workout-schedule',
      title: /*tr*/ 'Workout schedule',
      detail: /*tr*/ 'Plan the week’s sessions around your calendar and move them when a meeting takes the slot',
      apps: ['google-calendar'],
    ),
    Automation(
      id: 'hydration-nudge',
      title: /*tr*/ 'Hydration nudge',
      detail: /*tr*/ 'Through the working day, send a short nudge to drink water — quieter on days packed with meetings',
    ),
    Automation(
      id: 'sleep-wind-down',
      title: /*tr*/ 'Sleep wind-down',
      detail: /*tr*/ 'An hour before bed, close the day out: what is still open, what can wait until morning',
    ),
    Automation(
      id: 'meal-planner',
      title: /*tr*/ 'Meal planner',
      detail: /*tr*/ 'Each week, plan meals around your goals and the time you actually have to cook on each day',
    ),
    Automation(
      id: 'focus-blocks',
      title: /*tr*/ 'Focus blocks',
      detail: /*tr*/ 'Find the gaps in tomorrow’s calendar and hold the two longest as focus time before they fill up',
      apps: ['google-calendar'],
    ),
  ],
};

/// promptFor: what gets handed to the autopilot when a card is sent to chat —
/// the card's own wording, phrased as the request it is.
String promptFor(Automation automation) {
  final prompt = automation.prompt;
  if (prompt != null && prompt.isNotEmpty) return prompt;
  return 'Set up this automation for me — {detail}.'.trf({'detail': automation.detail.tr});
}
