import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../home/builder/builder_presets.dart'
    show appTypeDescriptions, appTypes, generateWebsitePrompt, mobileShortPrompt, websiteShortPrompt, websiteTypes;
import '../../core/i18n/i18n.dart';
import 'legal_presets.dart';

/// (components)/autopilot/instructionsCatalog.js + builderTemplates.js: the
/// starter instructions on the Autopilot home's Templates tab. Hand-curated;
/// editing this file is the whole update workflow.

class InstructionApp {
  const InstructionApp(this.label, this.icon, this.bg);
  final String label;
  final IconData icon;
  final Color bg;
}

/// INSTRUCTION_APPS.
const instructionApps = {
  // Lucide has no brand marks any more; a generic people glyph stands in.
  'linkedin': InstructionApp('LinkedIn', LucideIcons.users, Color(0xFF0A66C2)),
  'gmail': InstructionApp('Gmail', LucideIcons.mail, Color(0xFFEA4335)),
  'sheets': InstructionApp('Google Sheets', LucideIcons.sheet, Color(0xFF0F9D58)),
  'stripe': InstructionApp('Stripe', LucideIcons.creditCard, Color(0xFF635BFF)),
  'tiktok': InstructionApp('TikTok', LucideIcons.music2, Color(0xFF111827)),
  'calendar': InstructionApp(/*tr*/ 'Calendar', LucideIcons.calendar, Color(0xFF4285F4)),
  'web': InstructionApp(/*tr*/ 'The web', LucideIcons.globe, Color(0xFF475569)),
};

class InstructionCategory {
  const InstructionCategory(this.id, this.label, this.icon);
  final String id;
  final String label;
  final IconData icon;
}

/// INSTRUCTION_CATEGORIES (BUILDER_CATEGORIES first).
const instructionCategories = [
  InstructionCategory('builder-website', /*tr*/ 'Website', LucideIcons.monitor),
  InstructionCategory('builder-mobile', /*tr*/ 'Mobile app', LucideIcons.smartphone),
  InstructionCategory('builder-legal', /*tr*/ 'Legal page', LucideIcons.scale),
  InstructionCategory('business', /*tr*/ 'Business', LucideIcons.briefcase),
  InstructionCategory('productivity', /*tr*/ 'Productivity', LucideIcons.listChecks),
  InstructionCategory('finance', /*tr*/ 'Finance', LucideIcons.wallet),
  InstructionCategory('creative', /*tr*/ 'Creative', LucideIcons.palette),
  InstructionCategory('education', /*tr*/ 'Education', LucideIcons.graduationCap),
  InstructionCategory('home', /*tr*/ 'Home', LucideIcons.house),
  InstructionCategory('travel', /*tr*/ 'Travel', LucideIcons.plane),
];

const allCategories = 'all';

class Instruction {
  const Instruction({
    required this.id,
    required this.category,
    required this.title,
    required this.prompt,
    this.summary,
    this.tags = const [],
    this.apps = const [],
  });

  final String id;
  final String category;
  final String title;

  /// What Use and Copy hand over.
  final String prompt;

  /// The short line the card shows instead of a long builder brief.
  final String? summary;
  final List<String> tags;
  final List<String> apps;
}

String _slug(String value) =>
    value.toLowerCase().replaceAll('&', ' and ').replaceAll(RegExp('[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-|-$'), '');

Instruction _builderRow(String category, String key, String title, String summary, String prompt, String tag) =>
    Instruction(
      id: '$category-${_slug(key)}',
      category: category,
      title: title,
      summary: summary,
      prompt: prompt,
      tags: [tag, title.toLowerCase()],
    );

/// BUILDER_TEMPLATES: one row per website type, app type and legal page.
final List<Instruction> builderTemplates = [
  for (final t in websiteTypes)
    _builderRow('builder-website', t.id, t.label, websiteShortPrompt(t.id), generateWebsitePrompt(t.id), /*tr*/ 'website'),
  for (final t in appTypes)
    _builderRow(
      'builder-mobile',
      t.id,
      t.label,
      mobileShortPrompt(t.id),
      appTypeDescriptions[t.id] ?? '',
      /*tr*/ 'mobile app',
    ),
  for (final t in legalPresets) _builderRow('builder-legal', t.title, t.title, t.short, t.prompt, /*tr*/ 'legal'),
];

const _automations = [
  Instruction(
    id: 'find-new-clients',
    category: 'business',
    title: /*tr*/ 'Find new clients while I sleep',
    prompt: /*tr*/ 'Every night, hunt for 10 new companies that fit my client profile, find the right contact, and draft an email I can send in the morning.',
    tags: [/*tr*/ 'leads', /*tr*/ 'outreach', /*tr*/ 'sales'],
    apps: ['linkedin', 'gmail'],
  ),
  Instruction(
    id: 'track-competitors',
    category: 'business',
    title: /*tr*/ 'Track my competitors',
    prompt: /*tr*/ "Every Monday morning, check 3 competitors' websites, pricing, TikTok and LinkedIn for changes, and send me a brief.",
    tags: [/*tr*/ 'research', /*tr*/ 'monitoring', /*tr*/ 'brief'],
    apps: ['tiktok', 'linkedin'],
  ),
  Instruction(
    id: 'capture-leads',
    category: 'business',
    title: /*tr*/ 'Capture leads automatically',
    prompt: /*tr*/ 'Every morning, scan Gmail for new leads, log them in Google Sheets, and send intro replies.',
    tags: [/*tr*/ 'leads', /*tr*/ 'inbox', /*tr*/ 'CRM'],
    apps: ['gmail', 'sheets'],
  ),
  Instruction(
    id: 'tax-season',
    category: 'business',
    title: /*tr*/ 'Prepare me for tax season',
    prompt: /*tr*/ 'Every quarter, pull my income and expenses into a Google Sheet organized for my accountant.',
    tags: [/*tr*/ 'tax', /*tr*/ 'bookkeeping', /*tr*/ 'reports'],
    apps: ['stripe', 'sheets'],
  ),
  Instruction(
    id: 'brand-mentions',
    category: 'business',
    title: /*tr*/ 'Track brand mentions daily',
    prompt: /*tr*/ 'Every day, scan TikTok and the web for mentions of my company and summarize the sentiment.',
    tags: [/*tr*/ 'monitoring', /*tr*/ 'social', /*tr*/ 'sentiment'],
    apps: ['tiktok'],
  ),
  Instruction(
    id: 'revenue-summary',
    category: 'business',
    title: /*tr*/ 'Send me a weekly revenue summary',
    prompt: /*tr*/ "Every Monday morning, pull last week's Stripe numbers vs the prior week and surface what changed.",
    tags: [/*tr*/ 'revenue', /*tr*/ 'reports', /*tr*/ 'weekly'],
    apps: ['stripe'],
  ),
  Instruction(
    id: 'plan-my-day',
    category: 'productivity',
    title: /*tr*/ 'Plan my day each morning',
    prompt: /*tr*/ 'Every morning, read my inbox and calendar, then send me a prioritized plan for the day.',
    tags: [/*tr*/ 'planning', /*tr*/ 'inbox', /*tr*/ 'calendar'],
    apps: ['gmail', 'calendar'],
  ),
  Instruction(
    id: 'clean-inbox',
    category: 'productivity',
    title: /*tr*/ 'Clean up my inbox weekly',
    prompt: /*tr*/ 'Every Friday, archive newsletters, flag what needs a reply, and summarize what I missed.',
    tags: [/*tr*/ 'inbox', /*tr*/ 'cleanup', /*tr*/ 'weekly'],
    apps: ['gmail'],
  ),
  Instruction(
    id: 'summarize-meetings',
    category: 'productivity',
    title: /*tr*/ 'Summarize my meetings',
    prompt: /*tr*/ 'After each day, collect meeting notes into one doc with clear action items and owners.',
    tags: [/*tr*/ 'meetings', /*tr*/ 'notes', /*tr*/ 'follow-up'],
    apps: ['sheets'],
  ),
  Instruction(
    id: 'watch-cash-flow',
    category: 'finance',
    title: /*tr*/ 'Watch my cash flow',
    prompt: /*tr*/ 'Every week, compare income against spending and alert me when something looks off.',
    tags: [/*tr*/ 'cash flow', /*tr*/ 'alerts', /*tr*/ 'reports'],
    apps: ['stripe', 'sheets'],
  ),
  Instruction(
    id: 'chase-invoices',
    category: 'finance',
    title: /*tr*/ 'Chase unpaid invoices',
    prompt: /*tr*/ 'Every Monday, find overdue invoices and draft polite follow-up emails ready to send.',
    tags: [/*tr*/ 'invoices', /*tr*/ 'follow-up', /*tr*/ 'outreach'],
    apps: ['gmail', 'stripe'],
  ),
  Instruction(
    id: 'log-expenses',
    category: 'finance',
    title: /*tr*/ 'Log expenses automatically',
    prompt: /*tr*/ 'Every day, pull new receipts from my inbox into a categorized expense sheet.',
    tags: [/*tr*/ 'expenses', /*tr*/ 'receipts', /*tr*/ 'bookkeeping'],
    apps: ['sheets'],
  ),
  Instruction(
    id: 'draft-social-posts',
    category: 'creative',
    title: /*tr*/ 'Draft social posts weekly',
    prompt: /*tr*/ 'Every Sunday, draft a week of post ideas based on my brand voice and current trends.',
    tags: [/*tr*/ 'social', /*tr*/ 'drafting', /*tr*/ 'weekly'],
    apps: ['tiktok'],
  ),
  Instruction(
    id: 'trending-content',
    category: 'creative',
    title: /*tr*/ 'Find trending content ideas',
    prompt: /*tr*/ 'Every morning, scan TikTok trends in my niche and send me the top 5 with ready-made hooks.',
    tags: [/*tr*/ 'trends', /*tr*/ 'social', /*tr*/ 'ideas'],
    apps: ['tiktok'],
  ),
  Instruction(
    id: 'repurpose-content',
    category: 'creative',
    title: /*tr*/ 'Repurpose my best content',
    prompt: /*tr*/ 'Each week, turn my top performing post into formats for every other platform.',
    tags: [/*tr*/ 'content', /*tr*/ 'repurposing', /*tr*/ 'social'],
    apps: ['linkedin'],
  ),
  Instruction(
    id: 'teach-me-daily',
    category: 'education',
    title: /*tr*/ 'Teach me something daily',
    prompt: /*tr*/ "Every morning, send a 5-minute lesson on a topic I'm learning, with a quick quiz.",
    tags: [/*tr*/ 'learning', /*tr*/ 'daily', /*tr*/ 'quiz'],
    apps: ['gmail'],
  ),
  Instruction(
    id: 'industry-news',
    category: 'education',
    title: /*tr*/ 'Summarize industry news',
    prompt: /*tr*/ 'Every day, digest the top stories in my field into a two-minute read.',
    tags: [/*tr*/ 'news', /*tr*/ 'research', /*tr*/ 'digest'],
    apps: ['gmail'],
  ),
  Instruction(
    id: 'study-plan',
    category: 'education',
    title: /*tr*/ 'Build my study plan',
    prompt: /*tr*/ 'Break my learning goal into a weekly plan and track my progress in a sheet.',
    tags: [/*tr*/ 'learning', /*tr*/ 'planning', /*tr*/ 'tracking'],
    apps: ['sheets'],
  ),
  Instruction(
    id: 'plan-meals',
    category: 'home',
    title: /*tr*/ 'Plan my meals for the week',
    prompt: /*tr*/ 'Every Saturday, plan 7 dinners with a grocery list sorted by aisle.',
    tags: [/*tr*/ 'meals', /*tr*/ 'planning', /*tr*/ 'groceries'],
    apps: ['sheets'],
  ),
  Instruction(
    id: 'household-bills',
    category: 'home',
    title: /*tr*/ 'Track household bills',
    prompt: /*tr*/ 'Log recurring bills, warn me before due dates, and flag price increases.',
    tags: [/*tr*/ 'bills', /*tr*/ 'alerts', /*tr*/ 'tracking'],
    apps: ['sheets'],
  ),
  Instruction(
    id: 'family-events',
    category: 'home',
    title: /*tr*/ 'Organize family events',
    prompt: /*tr*/ 'Watch my inbox for school and family events and add them to my calendar.',
    tags: [/*tr*/ 'calendar', /*tr*/ 'inbox', /*tr*/ 'family'],
    apps: ['gmail', 'calendar'],
  ),
  Instruction(
    id: 'watch-flight-prices',
    category: 'travel',
    title: /*tr*/ 'Watch flight prices',
    prompt: /*tr*/ "Track fares for trips I'm planning and email me when prices drop.",
    tags: [/*tr*/ 'flights', /*tr*/ 'alerts', /*tr*/ 'prices'],
    apps: ['gmail'],
  ),
  Instruction(
    id: 'build-itinerary',
    category: 'travel',
    title: /*tr*/ 'Build my itinerary',
    prompt: /*tr*/ 'Turn my booked trips into a day-by-day itinerary with maps and times.',
    tags: [/*tr*/ 'itinerary', /*tr*/ 'planning', /*tr*/ 'trips'],
    apps: ['sheets'],
  ),
  Instruction(
    id: 'packing-list',
    category: 'travel',
    title: /*tr*/ 'Pack like a pro',
    prompt: /*tr*/ 'Before each trip, send a packing list based on the weather and trip length.',
    tags: [/*tr*/ 'packing', /*tr*/ 'weather', /*tr*/ 'trips'],
    apps: ['gmail'],
  ),
];

/// INSTRUCTIONS.
final List<Instruction> instructions = [...builderTemplates, ..._automations];

/// ACTIVE_CATEGORIES: categories that have at least one instruction.
List<InstructionCategory> get activeCategories =>
    instructionCategories.where((c) => instructions.any((i) => i.category == c.id)).toList();

InstructionCategory? categoryById(String id) => instructionCategories.where((c) => c.id == id).firstOrNull;

/// filterInstructions: by category, then by title, summary, prompt or tag,
/// in English or as shown in the current language.
List<Instruction> filterInstructions(String categoryId, [String query = '']) {
  final needle = query.trim().toLowerCase();
  bool has(String text) => text.toLowerCase().contains(needle) || text.tr.toLowerCase().contains(needle);
  return instructions.where((i) {
    if (categoryId != allCategories && i.category != categoryId) return false;
    if (needle.isEmpty) return true;
    return has(i.title) || has(i.summary ?? '') || has(i.prompt) || i.tags.any(has);
  }).toList();
}
