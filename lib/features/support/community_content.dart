import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';

/// supportLinks.js and communityContent.js: every destination and every line
/// of copy on the Community & Support page. Editing this file is the whole
/// update workflow, as on the web. The "Built this week" strip is commented
/// out on the web, so it is not carried over.

/// SUPPORT_LINKS. App routes start with "/"; anything else opens in the browser.
abstract final class SupportLinks {
  static const documentation = '/documentation';
  static const communityForum = 'https://discord.gg/kwwGXHXE3';
  static const contactSupport = 'https://support.woxelo.com';
  static const helpCenter = '/help-center';
  static const videoTutorials = '/tutorial-videos';
}

/// isExternalLink.
bool isExternalLink(String href) => href.isNotEmpty && !href.startsWith('/');

class SupportCard {
  const SupportCard({
    required this.key,
    required this.tone,
    required this.icon,
    required this.title,
    required this.sample,
    required this.description,
    required this.href,
  });

  final String key;

  /// TONE_CLASSES: the icon tile colour.
  final Color tone;
  final IconData icon;
  final String title;

  /// The speech-bubble question at the top of the card.
  final String sample;
  final String description;
  final String href;
}

const supportCards = [
  SupportCard(
    key: 'documentation',
    tone: AppColors.primary, // bg-primary-600
    icon: LucideIcons.bookOpen,
    title: /*tr*/ 'Documentation',
    sample: /*tr*/ 'How do I connect a custom domain to my published site?',
    description: /*tr*/ 'Step-by-step guides for every builder — website, mobile app, and legal pages.',
    href: SupportLinks.documentation,
  ),
  SupportCard(
    key: 'forum',
    tone: Color(0xFFF97316), // orange-500
    icon: LucideIcons.messagesSquare,
    title: /*tr*/ 'Community forum',
    sample: /*tr*/ 'Anyone else building a booking app? Want to compare notes.',
    description: /*tr*/ 'Ask, share what you are building, and see how other people solved the same problem.',
    href: SupportLinks.communityForum,
  ),
  SupportCard(
    key: 'support',
    tone: Color(0xFF10B981), // emerald-500
    icon: LucideIcons.lifeBuoy,
    title: /*tr*/ 'Contact support',
    sample: /*tr*/ 'My rebuild keeps timing out on a 6-page site — is that normal?',
    description: /*tr*/ 'Real replies from the Woxelo team, usually within a few hours on weekdays.',
    href: SupportLinks.contactSupport,
  ),
  SupportCard(
    key: 'help',
    tone: Color(0xFF9333EA), // purple-600
    icon: LucideIcons.circleQuestionMark,
    title: /*tr*/ 'Help center',
    sample: /*tr*/ 'My site published, but the old version is still showing — why?',
    description: /*tr*/ 'Answers to the questions people ask most, plus fixes for build, publish, and billing problems.',
    href: SupportLinks.helpCenter,
  ),
  SupportCard(
    key: 'videos',
    tone: Color(0xFFF43F5E), // rose-500
    icon: LucideIcons.circlePlay,
    title: /*tr*/ 'Video tutorial',
    sample: /*tr*/ 'How do I turn my published site into a mobile app?',
    description: /*tr*/ 'Watch the whole flow on screen — short walkthroughs of every builder, start to finish.',
    href: SupportLinks.videoTutorials,
  ),
];

class FaqItem {
  const FaqItem(this.key, this.question, this.answer);

  final String key;
  final String question;
  final String answer;
}

/// FAQ_ITEMS. Two answers await a copy review on the web (rebuild-scope,
/// publish-changes); keep them in step with communityContent.js.
const faqItems = [
  FaqItem(
    'rebuild-scope',
    /*tr*/ 'Why did my rebuild only change one page instead of all of them?',
    /*tr*/ 'A rebuild applies to whatever the prompt referred to. If you asked for a change on the page you had open, that is the only page that gets regenerated — the rest are left untouched on purpose, so one instruction cannot quietly rewrite the whole site. To change every page, say so in the prompt, or run the change page by page.',
  ),
  FaqItem(
    'restore-page',
    /*tr*/ 'Can I get back a page I accidentally overwrote?',
    /*tr*/ 'Yes. Open the builder settings panel and go to Version History — every save is kept there, and restoring one puts the page back exactly as it was. Restoring is itself a new version, so you can always undo the undo.',
  ),
  FaqItem(
    'models',
    /*tr*/ 'Which AI models can I choose from?',
    /*tr*/ 'Both Claude and GPT families are available from the model picker in the composer: Claude Sonnet 5, Opus 4.8, Haiku 4.5, 3.7 Sonnet and 3.5 Sonnet, plus GPT-5.6 Sol, GPT-5.6 Terra, GPT-o3 Mini, GPT-o1 and GPT-4o. Pick the model before you send the prompt — it applies to that generation.',
  ),
  FaqItem(
    'download-code',
    /*tr*/ "How do I download my site's code?",
    /*tr*/ 'Open the project in the website builder and choose Download ZIP from the toolbar menu. It packages the generated HTML, CSS, JS and assets exactly as they are published, so you can host the site anywhere.',
  ),
  FaqItem(
    'collaborators',
    /*tr*/ 'Can I invite someone else to work on my project?',
    /*tr*/ 'Yes. Open the project and use Collaborators to send an invite — they get a link that drops them straight into that project, so you are not sharing your account login with anyone.',
  ),
  FaqItem(
    'images',
    /*tr*/ 'Where do the images on my site come from?',
    /*tr*/ 'Two places, both in the image gallery: the built-in Pexels stock library, which you can filter by orientation, size and colour, and your own uploads. Anything you upload stays available to every project on your account.',
  ),
  FaqItem(
    'mobile-app',
    /*tr*/ 'Can I turn my website into a mobile app?',
    /*tr*/ 'Yes — the website-to-app converter builds a mobile app from a site you have already published, and there is a separate mobile app builder if you would rather start from scratch. Store connection is handled from the app settings once the build is ready.',
  ),
  FaqItem(
    'legal-pages',
    /*tr*/ 'Do I get a privacy policy and terms of service too?',
    /*tr*/ 'The legal page builder generates them for you from vetted templates — privacy policy, terms of service, cookie policy, DPA, refund policy and more. Generate one, edit the wording to match how you actually operate, and publish it alongside your site.',
  ),
  FaqItem(
    'audits',
    /*tr*/ 'How do I check my site for SEO or accessibility problems?',
    /*tr*/ 'Run the full website audit: it reports SEO, performance and accessibility separately, so you can see which one is actually holding the site back. For ongoing accessibility there is also the ADA compliance widget you can switch on per site.',
  ),
  FaqItem(
    'publish-changes',
    /*tr*/ 'Do my edits go live the moment I make them?',
    /*tr*/ 'No — editing changes your draft, and the published site only updates when you publish it. That means you can rebuild, restyle and experiment on a live project without visitors seeing half-finished work.',
  ),
];
