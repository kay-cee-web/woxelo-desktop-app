import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// The INTEGRATIONS list of (OtherFeatures)/integrations/page.jsx, with the AI
/// providers of (components)/integrations/aiProviders.js spread in first.
/// Ids, titles, copy, field names, placeholders and option values are the
/// web's, character for character — `name` is what the POST body carries.

enum FieldKind { text, password, select, date }

class FieldOption {
  const FieldOption(this.value, this.label);
  final String value;
  final String label;
}

class IntegrationField {
  const IntegrationField({
    required this.name,
    required this.label,
    required this.kind,
    this.placeholder = '',
    this.required = false,
    this.hint,
    this.options = const [],
    this.placeholderValues = const {},
  });

  final String name;
  final String label;
  final FieldKind kind;
  final String placeholder;
  final bool required;
  final String? hint;
  final List<FieldOption> options;

  /// Fills the {name} slots of [placeholder] once it is translated.
  final Map<String, String> placeholderValues;
}

/// "Stored securely & never shared. Get your key from <link>." [text] is translated
/// where drawn, with the link where {link} is.
class IntegrationNotice {
  const IntegrationNotice(this.linkLabel, this.href);
  final String text = /*tr*/ 'Stored securely & never shared. Get your key from {link}.';
  final String linkLabel;
  final String href;
}

class IntegrationService {
  const IntegrationService({
    required this.id,
    required this.title,
    required this.icon,
    required this.accentColor,
    required this.description,
    required this.fields,
    this.logo,
    this.notice,
  });

  final String id;
  final String title;

  /// The lucide fallback when there is no logo (or it fails to load).
  final IconData icon;
  final Color accentColor;

  /// Asset path, copied from weviy/public/integration-logos.
  final String? logo;
  final String description;
  final IntegrationNotice? notice;
  final List<IntegrationField> fields;
}

const _logoDir = 'assets/integrations';

const currencyOptions = [
  FieldOption('USD', /*tr*/ 'USD — US Dollar (\$)'),
  FieldOption('EUR', /*tr*/ 'EUR — Euro (€)'),
  FieldOption('GBP', /*tr*/ 'GBP — British Pound (£)'),
  FieldOption('NGN', /*tr*/ 'NGN — Nigerian Naira (₦)'),
  FieldOption('CAD', /*tr*/ 'CAD — Canadian Dollar (\$)'),
  FieldOption('AUD', /*tr*/ 'AUD — Australian Dollar (\$)'),
];

// ── aiProviders.js ───────────────────────────────────────────────────────────

/// BUILDER_MODELS (builder-launcher/builderModels.js), group "Claude".
const _claudeModels = [
  FieldOption('claude-fable-5-2', 'Claude Fable 5.2'),
  FieldOption('claude-opus-5-5', 'Claude Opus 5.5'),
  FieldOption('claude-sonnet-5-5', 'Claude Sonnet 5.5'),
  FieldOption('claude-haiku-5-5', 'Claude Haiku 5.5'),
  FieldOption('claude-sonnet-5', 'Claude Sonnet 5'),
  FieldOption('claude-opus-5', 'Claude Opus 5'),
  FieldOption('claude-opus-4-8', 'Claude Opus 4.8'),
  FieldOption('claude-haiku-4-5', 'Claude Haiku 4.5'),
];

/// BUILDER_MODELS, group "GPT".
const _gptModels = [
  FieldOption('gpt-6.2-astra', 'GPT-6.2 Astra'),
  FieldOption('gpt-6.2-sol', 'GPT-6.2 Sol'),
  FieldOption('gpt-6.1-terra', 'GPT-6.1 Terra'),
  FieldOption('gpt-6-luna', 'GPT-6 Luna'),
  FieldOption('gpt-5.6-sol', 'GPT-5.6 Sol'),
  FieldOption('gpt-5.6-terra', 'GPT-5.6 Terra'),
  FieldOption('gpt-5.6-luna', 'GPT-5.6 Luna'),
  FieldOption('gpt-5.3-codex', 'GPT-5.3 Codex'),
  FieldOption('gpt-5.2-pro', 'GPT-5.2 Pro'),
  FieldOption('gpt-5.2', 'GPT-5.2'),
  FieldOption('gpt-5.1', 'GPT-5.1'),
  FieldOption('gpt-5-pro', 'GPT-5 Pro'),
  FieldOption('gpt-5', 'GPT-5'),
  FieldOption('gpt-5-mini', 'GPT-5 Mini'),
  FieldOption('gpt-5-nano', 'GPT-5 Nano'),
  FieldOption('gpt-4.1', 'GPT-4.1'),
  FieldOption('gpt-4.1-mini', 'GPT-4.1 Mini'),
  FieldOption('gpt-4o', 'GPT-4o'),
  FieldOption('gpt-4o-mini', 'GPT-4o Mini'),
];

const _geminiModels = [
  FieldOption('gemini-2.5-pro', 'Gemini 2.5 Pro'),
  FieldOption('gemini-2.5-flash', 'Gemini 2.5 Flash'),
  FieldOption('gemini-2.0-flash', 'Gemini 2.0 Flash'),
];

IntegrationField _apiKeyField(String placeholder) => IntegrationField(
      name: 'api_key',
      label: /*tr*/ 'API Key',
      kind: FieldKind.password,
      placeholder: placeholder,
      required: true,
    );

IntegrationField _modelField(String providerTitle, List<FieldOption> options) => IntegrationField(
      name: 'model',
      label: /*tr*/ 'Default Model',
      kind: FieldKind.select,
      placeholder: /*tr*/ 'Select a {provider} model',
      placeholderValues: {'provider': providerTitle},
      hint: /*tr*/ 'Used for all AI features unless overridden per task.',
      options: options,
    );

final aiProviderIntegrations = [
  IntegrationService(
    id: 'anthropic',
    title: 'Anthropic Claude',
    icon: LucideIcons.sparkles,
    accentColor: const Color(0xFFD97757),
    description: /*tr*/ 'Reasoning, analysis, and generation.',
    notice: const IntegrationNotice('console.anthropic.com', 'https://console.anthropic.com'),
    fields: [_apiKeyField('sk-ant-api03-••••••••••••••••'), _modelField('Anthropic Claude', _claudeModels)],
  ),
  IntegrationService(
    id: 'openai',
    title: 'OpenAI',
    icon: LucideIcons.bot,
    accentColor: const Color(0xFF10A37F),
    description: /*tr*/ 'GPT-4o, o3, and other OpenAI models.',
    notice: const IntegrationNotice('platform.openai.com', 'https://platform.openai.com/api-keys'),
    fields: [_apiKeyField('sk-proj-••••••••••••••••'), _modelField('OpenAI', _gptModels)],
  ),
  IntegrationService(
    id: 'gemini',
    title: 'Google Gemini',
    icon: LucideIcons.brain,
    accentColor: const Color(0xFF4285F4),
    description: /*tr*/ 'Gemini 2.5 Pro & Flash for long-context.',
    notice: const IntegrationNotice('aistudio.google.com', 'https://aistudio.google.com/app/apikey'),
    fields: [_apiKeyField('AIza••••••••••••••••'), _modelField('Google Gemini', _geminiModels)],
  ),
];

// ── page.jsx ─────────────────────────────────────────────────────────────────

const _password = FieldKind.password;
const _text = FieldKind.text;
const _select = FieldKind.select;

final integrationCatalog = <IntegrationService>[
  ...aiProviderIntegrations,

  // Email Marketing
  const IntegrationService(
    id: 'mailchimp', title: 'Mailchimp', icon: LucideIcons.mail, accentColor: Color(0xFFFFE01B),
    logo: '$_logoDir/mailchimp.png',
    description: /*tr*/ 'Manage email campaigns, build subscriber lists, and analyze performance with ease.',
    fields: [
      IntegrationField(name: 'api_key', label: /*tr*/ 'API Key', kind: _password, placeholder: '•••••••••••••••', required: true),
      IntegrationField(name: 'list_id', label: /*tr*/ 'List ID', kind: _text, placeholder: 'abc123xyz', required: true),
    ],
  ),
  const IntegrationService(
    id: 'sendinblue', title: 'Brevo (Sendinblue)', icon: LucideIcons.send, accentColor: Color(0xFF00A651),
    logo: '$_logoDir/brevo.png',
    description: /*tr*/ 'Email & SMS marketing — manage contacts, automate workflows, track engagement.',
    fields: [
      IntegrationField(name: 'api_key', label: /*tr*/ 'API Key', kind: _password, placeholder: 'xkeysib-•••••••', required: true),
      IntegrationField(name: 'list_id', label: /*tr*/ 'List ID', kind: _text, placeholder: '12345', required: true),
    ],
  ),
  const IntegrationService(
    id: 'klaviyo', title: 'Klaviyo', icon: LucideIcons.activity, accentColor: Color(0xFFEF6351),
    logo: '$_logoDir/klaviyo.jpg',
    description: /*tr*/ 'Advanced email & SMS automation. Personalize experiences and drive revenue growth.',
    fields: [
      IntegrationField(name: 'api_key', label: /*tr*/ 'API Key', kind: _password, placeholder: 'pk_•••••••••••••', required: true),
      IntegrationField(name: 'list_id', label: /*tr*/ 'List ID', kind: _text, placeholder: 'LIST_ID', required: true),
    ],
  ),
  const IntegrationService(
    id: 'convertkit', title: 'ConvertKit', icon: LucideIcons.messageSquare, accentColor: Color(0xFF44B1FF),
    logo: '$_logoDir/convertkit.png',
    description: /*tr*/ 'Nurture your audience with email sequences. Grow your creator business effortlessly.',
    fields: [
      IntegrationField(name: 'api_key', label: /*tr*/ 'API Key', kind: _password, placeholder: '•••••••••••••••', required: true),
      IntegrationField(name: 'form_id', label: /*tr*/ 'Form ID', kind: _text, placeholder: '123456', required: true),
    ],
  ),
  const IntegrationService(
    id: 'activecampaign', title: 'ActiveCampaign', icon: LucideIcons.chartNoAxesColumn, accentColor: Color(0xFF007ACE),
    logo: '$_logoDir/activecampaign.png',
    description: /*tr*/ 'Powerful marketing automation — contacts, personalized emails, customer journeys.',
    fields: [
      IntegrationField(name: 'api_key', label: /*tr*/ 'API Key', kind: _password, placeholder: '•••••••••••••••', required: true),
      IntegrationField(name: 'list_id', label: /*tr*/ 'List ID', kind: _text, placeholder: '1', required: true),
    ],
  ),
  const IntegrationService(
    id: 'mailerlite', title: 'MailerLite', icon: LucideIcons.mail, accentColor: Color(0xFF09B371),
    logo: '$_logoDir/mailerlite.jpg',
    description: /*tr*/ 'Simple email marketing — drag-and-drop campaigns, automation, and landing pages.',
    fields: [
      IntegrationField(name: 'api_key', label: /*tr*/ 'API Key', kind: _password, placeholder: '•••••••••••••••', required: true),
      IntegrationField(name: 'group_id', label: /*tr*/ 'Group ID', kind: _text, placeholder: '123456789', required: true),
    ],
  ),
  const IntegrationService(
    id: 'getresponse', title: 'GetResponse', icon: LucideIcons.refreshCw, accentColor: Color(0xFF00BAFF),
    logo: '$_logoDir/getresponse.jpg',
    description: /*tr*/ 'Grow your list, send newsletters, and automate follow-up sequences with ease.',
    fields: [
      IntegrationField(name: 'api_key', label: /*tr*/ 'API Key', kind: _password, placeholder: '•••••••••••••••', required: true),
      IntegrationField(name: 'campaign_id', label: /*tr*/ 'Campaign ID', kind: _text, placeholder: 'CAMPAIGN_ID', required: true),
    ],
  ),

  // Analytics
  const IntegrationService(
    id: 'google_analytics', title: 'Google Analytics', icon: LucideIcons.chartNoAxesColumnIncreasing,
    accentColor: Color(0xFFE37400),
    logo: '$_logoDir/google_analytics.png',
    description: /*tr*/ 'Track website traffic, user behaviour, conversions, and growth metrics.',
    fields: [
      IntegrationField(
          name: 'tracking_id', label: /*tr*/ 'Tracking ID', kind: _text, placeholder: /*tr*/ 'UA-XXXXXXXXX-X or G-XXXXXXXX', required: true),
      IntegrationField(name: 'property_id', label: /*tr*/ 'Property ID', kind: _text, placeholder: '123456789', required: true),
    ],
  ),

  // Messaging & Support
  const IntegrationService(
    id: 'twilio', title: 'Twilio', icon: LucideIcons.phone, accentColor: Color(0xFFF22F46),
    logo: '$_logoDir/twilio.png',
    description: /*tr*/ 'SMS, voice, and WhatsApp messaging at scale — programmable communication APIs.',
    fields: [
      IntegrationField(
          name: 'account_sid', label: /*tr*/ 'Account SID', kind: _password, placeholder: 'ACxxxxxxxxxxxxxxxx', required: true),
      IntegrationField(name: 'auth_token', label: /*tr*/ 'Auth Token', kind: _password, placeholder: '•••••••••••••••', required: true),
      IntegrationField(name: 'phone_number', label: /*tr*/ 'Phone Number', kind: _text, placeholder: '+1234567890', required: true),
    ],
  ),

  // Payments
  const IntegrationService(
    id: 'stripe', title: 'Stripe', icon: LucideIcons.creditCard, accentColor: Color(0xFF635BFF),
    logo: '$_logoDir/stripe.png',
    description: /*tr*/ 'Secure online payments — credit cards, subscriptions, and global transactions.',
    fields: [
      IntegrationField(
          name: 'publishable_key', label: /*tr*/ 'Publishable Key', kind: _password, placeholder: 'pk_live_•••••', required: true),
      IntegrationField(name: 'secret_key', label: /*tr*/ 'Secret Key', kind: _password, placeholder: 'sk_live_•••••', required: true),
      IntegrationField(
          name: 'currency_code', label: /*tr*/ 'Currency', kind: _select, placeholder: /*tr*/ 'Select currency', required: true,
          options: currencyOptions),
    ],
  ),
  const IntegrationService(
    id: 'paypal', title: 'PayPal', icon: LucideIcons.globe, accentColor: Color(0xFF003087),
    logo: '$_logoDir/paypal.png',
    description: /*tr*/ 'Global payments via PayPal wallets, cards, and Buy Now Pay Later — trusted worldwide.',
    fields: [
      IntegrationField(name: 'client_id', label: /*tr*/ 'Client ID', kind: _password, placeholder: 'AZ•••••••••••••••', required: true),
      IntegrationField(
          name: 'secret_key', label: /*tr*/ 'Client Secret', kind: _password, placeholder: 'EL•••••••••••••••', required: true),
      IntegrationField(
          name: 'currency_code', label: /*tr*/ 'Currency', kind: _select, placeholder: /*tr*/ 'Select currency', required: true,
          options: currencyOptions),
    ],
  ),
  const IntegrationService(
    id: 'paystack', title: 'Paystack', icon: LucideIcons.creditCard, accentColor: Color(0xFF00C3F7),
    logo: '$_logoDir/paystack.png',
    description: /*tr*/ 'Accept payments from cards, bank transfers, USSD, and mobile money — built for Africa.',
    fields: [
      IntegrationField(name: 'publishable_key', label: /*tr*/ 'Public Key', kind: _password, placeholder: 'pk_live_•••••', required: true),
      IntegrationField(name: 'secret_key', label: /*tr*/ 'Secret Key', kind: _password, placeholder: 'sk_live_•••••', required: true),
      IntegrationField(
        name: 'currency_code', label: /*tr*/ 'Currency', kind: _select, placeholder: /*tr*/ 'Select currency', required: true,
        options: [
          FieldOption('NGN', /*tr*/ 'NGN — Nigerian Naira (₦)'),
          FieldOption('GHS', /*tr*/ 'GHS — Ghanaian Cedi (₵)'),
          FieldOption('ZAR', /*tr*/ 'ZAR — South African Rand (R)'),
          FieldOption('KES', /*tr*/ 'KES — Kenyan Shilling (KSh)'),
          FieldOption('USD', /*tr*/ 'USD — US Dollar (\$)'),
        ],
      ),
    ],
  ),
  const IntegrationService(
    id: 'square', title: 'Square', icon: LucideIcons.shoppingBag, accentColor: Color(0xFF1A1A1A),
    logo: '$_logoDir/square.png',
    description: /*tr*/ 'Unified payments for in-person and online sales — cards, Apple Pay, and Google Pay.',
    fields: [
      IntegrationField(
          name: 'application_id', label: /*tr*/ 'Application ID', kind: _text, placeholder: 'sq0idp-•••••••••••••••', required: true),
      IntegrationField(
          name: 'access_token', label: /*tr*/ 'Access Token', kind: _password, placeholder: 'EAAAl•••••••••••••••••', required: true),
      IntegrationField(
          name: 'location_id', label: /*tr*/ 'Location ID', kind: _text, placeholder: 'LID:•••••••••••••••••••', required: true),
    ],
  ),
  const IntegrationService(
    id: 'razorpay', title: 'Razorpay', icon: LucideIcons.dollarSign, accentColor: Color(0xFF3395FF),
    logo: '$_logoDir/razorpay.jpg',
    description: /*tr*/ "India's leading payment gateway — UPI, cards, netbanking, wallets, and EMI.",
    fields: [
      IntegrationField(name: 'key_id', label: /*tr*/ 'Key ID', kind: _password, placeholder: 'rzp_live_•••••••••••••••', required: true),
      IntegrationField(
          name: 'key_secret', label: /*tr*/ 'Key Secret', kind: _password, placeholder: '•••••••••••••••••••••••', required: true),
      IntegrationField(
          name: 'currency_code', label: /*tr*/ 'Currency', kind: _select, placeholder: /*tr*/ 'Select currency', required: true,
          options: currencyOptions),
    ],
  ),

  // Rules
  const IntegrationService(
    id: 'shipping_rules', title: /*tr*/ 'Shipping Rules', icon: LucideIcons.truck, accentColor: Color(0xFF0EA5E9),
    logo: '$_logoDir/shipping_rules.png',
    description: /*tr*/ 'Define shipping fees, minimum cart values, and location-based delivery rules.',
    fields: [
      IntegrationField(name: 'name', label: /*tr*/ 'Rule Name', kind: _text, placeholder: /*tr*/ 'Free Shipping', required: true),
      IntegrationField(name: 'shipping_fee', label: /*tr*/ 'Shipping Fee', kind: _text, placeholder: '0.00', required: true),
      IntegrationField(name: 'min_cart_value', label: /*tr*/ 'Min Cart Value', kind: _text, placeholder: '50.00'),
      IntegrationField(name: 'location', label: /*tr*/ 'Location', kind: _text, placeholder: /*tr*/ 'Lagos, Nigeria'),
    ],
  ),
  const IntegrationService(
    id: 'discount_rules', title: /*tr*/ 'Discount Rules', icon: LucideIcons.tag, accentColor: Color(0xFFF43F5E),
    logo: '$_logoDir/discount_rules.jpg',
    description: /*tr*/ 'Create discount codes with percentage or fixed amounts, expiry dates, and cart minimums.',
    fields: [
      IntegrationField(name: 'name', label: /*tr*/ 'Rule Name', kind: _text, placeholder: /*tr*/ 'Summer Sale', required: true),
      IntegrationField(name: 'discount_code', label: /*tr*/ 'Discount Code', kind: _text, placeholder: 'SUMMER20', required: true),
      IntegrationField(
        name: 'discount_type', label: /*tr*/ 'Discount Type', kind: _select, placeholder: /*tr*/ 'Select type', required: true,
        options: [FieldOption('percentage', /*tr*/ 'Percentage (%)'), FieldOption('fixed', /*tr*/ 'Fixed Amount')],
      ),
      IntegrationField(name: 'discount_value', label: /*tr*/ 'Discount Value', kind: _text, placeholder: '20', required: true),
      IntegrationField(name: 'minimum_cart_value', label: /*tr*/ 'Min Cart Value', kind: _text, placeholder: '0.00'),
      IntegrationField(name: 'expiry_date', label: /*tr*/ 'Expiry Date', kind: FieldKind.date),
    ],
  ),
];

/// KNOWN_IDS: saved records for any other service are dropped on load.
final knownIntegrationIds = {for (final s in integrationCatalog) s.id};
