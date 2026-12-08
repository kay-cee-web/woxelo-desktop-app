/// LEGAL_TYPES in builder-launcher/builderPresets.jsx: the legal page briefs.
///
/// Generated from the web source; keep in step with builderPresets.jsx.
class LegalPreset {
  const LegalPreset({required this.title, required this.short, required this.prompt});

  final String title;
  final String short;
  final String prompt;
}

const legalPresets = [
  LegalPreset(
    title: /*tr*/ 'Privacy Policy',
    short: /*tr*/ 'Write a GDPR- and CCPA-compliant privacy policy for my business',
    prompt: 'Act as a professional legal writer.\n\nGenerate a legally compliant, website-ready Privacy Policy for a [business type] that operates in [country/state] and serves users in [target regions].\n\nThe business collects: [list types of personal data collected].\n\nStructure the document with clear section headings and formal legal tone. Include:\n\n1. Introduction & Scope\n2. Definitions\n3. Information We Collect (personal, technical, cookies, third-party sources)\n4. How We Use Information\n5. Legal Basis for Processing (GDPR if applicable)\n6. Sharing & Disclosure of Data\n7. International Data Transfers\n8. Data Retention Period\n9. User Rights (GDPR, CCPA, or relevant local laws)\n10. Data Security Measures\n11. Cookies & Tracking Technologies\n12. Children\'s Privacy\n13. Changes to This Policy\n14. Contact Information\n\nEnsure clarity, transparency, and compliance with GDPR, CCPA, and other applicable regulations.\nUse professional but understandable language.',
  ),
  LegalPreset(
    title: /*tr*/ 'Terms of Service',
    short: /*tr*/ 'Draft terms of service covering accounts, payments, liability and termination',
    prompt: 'Act as a corporate attorney.\n\nDraft comprehensive Terms of Service for a [business/platform type] operating in [jurisdiction].\n\nUse structured headings and formal legal language. Include:\n\n1. Acceptance of Terms\n2. Eligibility & Account Registration\n3. User Responsibilities\n4. Acceptable Use Restrictions\n5. Intellectual Property Rights\n6. Payments & Billing (if applicable)\n7. Subscription Terms (if applicable)\n8. Disclaimers of Warranties\n9. Limitation of Liability\n10. Indemnification\n11. Termination Rights\n12. Governing Law & Dispute Resolution\n13. Modifications to Terms\n14. Contact Information\n\nEnsure the terms protect the business while remaining fair and enforceable.',
  ),
  LegalPreset(
    title: /*tr*/ 'Data Processing Agreement',
    short: /*tr*/ 'Draft a GDPR Article 28 data processing agreement between controller and processor',
    prompt: 'Act as a data protection attorney.\n\nDraft a legally compliant Data Processing Agreement (DPA) between a Data Controller and a Data Processor operating under GDPR and applicable data protection laws.\n\nThe agreement is for a [type of service/platform] processing data on behalf of [business/organization type] in [jurisdiction].\n\nStructure with formal legal headings and include:\n\n1. Definitions & Interpretation\n2. Subject Matter & Duration of Processing\n3. Nature & Purpose of Processing\n4. Types of Personal Data & Categories of Data Subjects\n5. Obligations of the Data Controller\n6. Obligations of the Data Processor\n7. Sub-Processors (approval, liability, obligations)\n8. Data Subject Rights Assistance\n9. Security Measures (Article 32 GDPR)\n10. Personal Data Breach Notification\n11. Data Protection Impact Assessments (DPIA)\n12. International Data Transfers (SCCs, adequacy decisions)\n13. Confidentiality Obligations\n14. Audit Rights & Compliance Demonstration\n15. Term & Termination\n16. Return or Deletion of Data upon Termination\n17. Liability & Indemnification\n18. Governing Law & Jurisdiction\n\nEnsure full compliance with GDPR Articles 28 & 29, CCPA where applicable, and relevant national data protection laws.\nUse precise legal language appropriate for B2B contracts.',
  ),
  LegalPreset(
    title: /*tr*/ 'Cookie Policy',
    short: /*tr*/ 'Write a cookie policy covering every category of cookie my site sets',
    prompt: 'Generate a transparent Cookie Policy for a [website type] operating in [region].\n\nStructure with clear sections:\n\n1. What Are Cookies\n2. Types of Cookies Used:\n   - Essential\n   - Functional\n   - Analytics\n   - Marketing\n3. Third-Party Cookies ([list services e.g., Google Analytics, Facebook Pixel])\n4. Purpose of Each Cookie Category\n5. How Users Can Control or Disable Cookies\n6. Cookie Consent Banner Explanation\n7. Compliance with GDPR & EU Cookie Directive\n8. Updates to This Policy\n9. Contact Information\n\nUse plain language while maintaining legal clarity.',
  ),
  LegalPreset(
    title: /*tr*/ 'Refund Policy',
    short: /*tr*/ 'Draft a refund policy with eligibility, timeframes and the request procedure',
    prompt: 'Draft a professional Refund Policy for a [product/service type] business in [jurisdiction].\n\nInclude:\n\n1. Eligibility Criteria\n2. Refund Timeframe (e.g., 30 days)\n3. Full vs Partial Refund Conditions\n4. Non-Refundable Items\n5. Refund Request Procedure\n6. Processing Time\n7. Refund Method (original payment method)\n8. Chargebacks & Disputes\n9. Policy Updates\n\nEnsure it balances customer satisfaction with business protection.',
  ),
  LegalPreset(
    title: /*tr*/ 'Disclaimer',
    short: /*tr*/ 'Write a disclaimer covering advice, accuracy, external links and liability',
    prompt: 'Generate a comprehensive legal Disclaimer for a [industry/niche] website.\n\nInclude:\n\n1. No Professional Advice Disclaimer (if applicable)\n2. Accuracy of Information\n3. External Links Disclaimer\n4. Affiliate Disclosure (if applicable)\n5. Limitation of Liability\n6. Earnings Disclaimer (if relevant)\n7. Errors & Omissions\n8. Website Availability\n9. Governing Law\n\nUse protective legal language without sounding aggressive.',
  ),
  LegalPreset(
    title: /*tr*/ 'Copyright Notice',
    short: /*tr*/ 'Write a copyright notice with permitted uses and a DMCA takedown process',
    prompt: 'Create a strong Copyright Notice for a website owned by [company name].\n\nInclude:\n\n1. Ownership Statement\n2. Protected Content Types (text, graphics, logos, code, videos)\n3. Permitted Uses\n4. Prohibited Uses\n5. Fair Use Statement\n6. DMCA Takedown Procedure\n7. Reporting Copyright Infringement\n8. Legal Consequences of Violations\n\nMake it enforceable and professional.',
  ),
  LegalPreset(
    title: /*tr*/ 'Acceptable Use Policy',
    short: /*tr*/ 'Draft an acceptable use policy with prohibited activities and enforcement',
    prompt: 'Draft an Acceptable Use Policy for a [platform/service].\n\nClearly define:\n\n1. Prohibited Activities (illegal acts, spam, harassment, hacking)\n2. Content Standards\n3. User Conduct Expectations\n4. Reporting Violations\n5. Monitoring & Enforcement Rights\n6. Consequences (warnings, suspension, termination)\n7. Appeals Process\n8. Policy Updates\n\nEnsure clarity and strong enforcement rights.',
  ),
  LegalPreset(
    title: /*tr*/ 'DMCA Policy',
    short: /*tr*/ 'Write a DMCA policy with reporting, counter-notice and repeat-infringer rules',
    prompt: 'Write a DMCA Policy for a [platform type].\n\nInclude:\n\n1. Copyright Infringement Reporting Process\n2. Required Information for DMCA Notices\n3. Counter-Notification Procedure\n4. Repeat Infringer Policy\n5. Designated Copyright Agent Details\n6. Good Faith Requirements\n7. Misrepresentation Penalties\n\nEnsure compliance with the U.S. Digital Millennium Copyright Act.',
  ),
  LegalPreset(
    title: /*tr*/ 'EULA',
    short: /*tr*/ 'Draft an end user license agreement for my software or app',
    prompt: 'Draft a comprehensive End User License Agreement for [software/app name].\n\nInclude:\n\n1. License Grant\n2. Usage Restrictions\n3. Intellectual Property Ownership\n4. Updates & Modifications\n5. Data Collection Disclosure\n6. Warranty Disclaimer\n7. Limitation of Liability\n8. Indemnification\n9. Termination\n10. Export Compliance\n11. Governing Law\n\nMake it enforceable and software-industry standard.',
  ),
  LegalPreset(
    title: /*tr*/ 'Accessibility Statement',
    short: /*tr*/ 'Write a WCAG 2.1 AA accessibility statement with features and feedback',
    prompt: 'Generate an Accessibility Statement for a website committed to WCAG 2.1 Level AA compliance.\n\nInclude:\n\n1. Commitment to Accessibility\n2. Accessibility Features\n3. Supported Assistive Technologies\n4. Known Limitations\n5. Ongoing Improvements\n6. Feedback Mechanism\n7. Contact Information\n\nDemonstrate genuine commitment to inclusive design.',
  ),
];
