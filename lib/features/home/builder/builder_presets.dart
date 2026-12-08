// Port of builder-launcher/builderPresets.jsx — the website, mobile-app and
// funnel presets (type chips, one-line prefills, placeholder rotations and the
// long prompts). Legal presets are not ported.
//
// `short` vs the full prompt: a chip drops the one-line `short` into the
// composer; the long versions (website page outlines, app descriptions) are the
// browsable templates.
//
// GENERATED from the web source — keep the copy in step with builderPresets.jsx.
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'builder_modes.dart';

/* ─────────────────────────── WEBSITE ─────────────────────────── */

const websitePlaceholders = <String>[
  /*tr*/ 'Build me a clone of netflix...',
  /*tr*/ 'Create a modern e-commerce store...',
  /*tr*/ 'Design a portfolio website...',
  /*tr*/ 'Make a task management app...',
  /*tr*/ 'Build a restaurant booking system...',
];

const websiteTypes = <BuilderTypeChip>[
  BuilderTypeChip(id: 'E-commerce', label: /*tr*/ 'E-commerce', icon: LucideIcons.creditCard),
  BuilderTypeChip(id: 'Education', label: /*tr*/ 'Education', icon: LucideIcons.layers),
  BuilderTypeChip(id: 'Blog & Magazine', label: /*tr*/ 'Blog & Magazine', icon: LucideIcons.monitor),
  BuilderTypeChip(id: 'Real Estate', label: /*tr*/ 'Real Estate', icon: LucideIcons.eye),
  BuilderTypeChip(id: 'Business', label: /*tr*/ 'Business', icon: LucideIcons.briefcase),
  BuilderTypeChip(id: 'Health & Wellness', label: /*tr*/ 'Health & Wellness', icon: LucideIcons.sparkles),
  BuilderTypeChip(id: 'Landing Pages', label: /*tr*/ 'Landing Pages', icon: LucideIcons.globe),
  BuilderTypeChip(id: 'Technology & IT', label: /*tr*/ 'Technology & IT', icon: LucideIcons.smartphone),
  BuilderTypeChip(id: 'Events', label: /*tr*/ 'Events', icon: LucideIcons.paperclip),
  BuilderTypeChip(id: 'Non-profit & Charity', label: /*tr*/ 'Non-profit & Charity', icon: LucideIcons.user),
  BuilderTypeChip(id: 'Restaurants & Food', label: /*tr*/ 'Restaurants & Food', icon: LucideIcons.mic),
  BuilderTypeChip(id: 'Portfolio & Creative', label: /*tr*/ 'Portfolio & Creative', icon: LucideIcons.shuffle),
];

/// The one-line prompt each website chip puts in the composer, keyed by id.
const websiteShortPrompts = <String, String>{
  'E-commerce': /*tr*/ 'Create a premium, high-converting online store for a modern product brand',
  'Education': /*tr*/ 'Create a credibility-focused site for a school or online academy, built around outcomes',
  'Blog & Magazine': /*tr*/ 'Create a content-focused site for a blog or digital magazine',
  'Real Estate': /*tr*/ 'Create a trust-focused site for a real estate agency, built around property search',
  'Business': /*tr*/ 'Create a professional, authority-driven site for a service-based business',
  'Health & Wellness': /*tr*/ 'Create a calm, high-trust site for a wellness clinic with easy booking',
  'Landing Pages': /*tr*/ 'Create a high-converting landing page that communicates value and drives action',
  'Technology & IT': /*tr*/ 'Create a sleek, innovation-driven site for a tech startup or SaaS product',
  'Events': /*tr*/ 'Create a high-energy site for an event or conference, built around registration',
  'Non-profit & Charity': /*tr*/ 'Create a heartfelt site for a nonprofit, built around donations and impact',
  'Restaurants & Food': /*tr*/ 'Create an appetite-driven site for a restaurant with menu and reservations',
  'Portfolio & Creative': /*tr*/ 'Create a bold, visually immersive portfolio for a creative professional',
};

/// WEBSITE_PROMPTS — the full page-by-page outline per website type.
const websitePrompts = <String, String>{
  'Health & Wellness': r'''Create a high-trust, emotionally reassuring website for a premium wellness clinic offering therapy, counseling, and holistic treatments.

 Target Audience
• Professionals aged 25–55
• Struggling with stress, burnout, anxiety, or lifestyle imbalance
• Seeking expert guidance and long-term wellness

 Required Structure
1. Hero – transformation-focused headline + calming CTA
2. Services Overview – clearly explained, benefit-driven
3. Practitioner Profiles – credentials + human warmth
4. What to Expect – reduce uncertainty
5. Testimonials – authentic and emotional
6. Booking Section – frictionless
7. FAQ – address common hesitations
8. Footer – contact info + trust elements

 Design Direction
• Soft neutral tones (sage, beige, muted blues)
• Spacious layout, minimal clutter
• Warm, natural photography

 Conversion Focus
• Empathy-first messaging
• Build safety and credibility
• Gentle but consistent CTAs''',
  'E-commerce': r'''Create a premium, high-converting e-commerce website for a modern product-based brand.

 Target Audience
• 20–40-year-old online shoppers
• Value quality, design, and smooth shopping
• Frustrated by cluttered, low-trust stores

 Required Structure
1. Hero – strong brand positioning + featured products
2. Collections / Categories – intuitive navigation
3. Product Grid – smart filtering
4. Product Pages – immersive images + reviews
5. Social Proof – user-generated content
6. Trust Section – shipping, returns, guarantees
7. Email Capture – incentive-driven
8. Footer – policies + support

 Design Direction
• Clean, bold, product-first layout
• Large photography
• Seamless mobile shopping

 Conversion Focus
• Reduce cart friction
• Clear pricing and shipping
• Strong "Add to Cart" visibility''',
  'Portfolio & Creative': r'''Build a bold, visually immersive portfolio website for a creative professional.

 Target Audience
• Agencies, hiring managers, premium clients
• Looking for talent with depth and originality

 Required Structure
1. Hero – strong positioning statement
2. Featured Projects – high-impact visuals
3. Case Studies – process + results
4. Testimonials – credibility proof
5. About Section – personality + philosophy
6. Contact / Booking – easy outreach
7. Footer – minimal & elegant

 Design Direction
• Typography-driven design
• Dark/light mode option
• Smooth transitions, immersive visuals

 Conversion Focus
• Showcase impact, not just aesthetics
• Make contact effortless''',
  'Business': r'''Create a professional, authority-driven website for a service-based business.

 Target Audience
• Decision-makers and business owners
• Concerned about ROI and reliability

 Required Structure
1. Hero – bold value proposition
2. Services – clearly structured solutions
3. Case Studies – measurable results
4. Why Choose Us – differentiation
5. Testimonials – high-trust social proof
6. Consultation CTA – repeated strategically
7. FAQ – remove objections
8. Footer – corporate minimal

 Design Direction
• Clean corporate-modern style
• Strong hierarchy
• Confident color palette (deep blue / charcoal)

 Conversion Focus
• Authority positioning
• ROI-driven messaging''',
  'Landing Pages': r'''Create a high-converting landing page that instantly communicates value and drives action.

 Target Audience
• Clearly define industry and experience level
• Identify pain points and desired transformation

 Required Sections (Exact Order)
1. Hero – bold benefit headline + primary CTA
2. Problem → Solution
3. Key Benefits (3–6 result-driven bullets)
4. How It Works (3 simple steps)
5. Social Proof (testimonials, stats, logos)
6. Offer / Pricing
7. Strong CTA (repeated)
8. FAQ
9. Footer

 Design Requirements
• Modern, clean, mobile-first
• Clear visual hierarchy
• High-contrast CTAs

 Conversion Rules
• Persuasive copy
• Emotional + logical triggers
• Scannable layout''',
  'Education': r'''Create a modern, credibility-focused website for an educational institution or online academy.

 Target Audience
• Students and parents
• Seeking clarity, trust, and career outcomes

 Required Structure
1. Hero – outcome-driven headline
2. Programs / Courses – structured clearly
3. Learning Experience – what makes it different
4. Instructor Profiles – authority + warmth
5. Testimonials / Success Stories
6. Enrollment CTA
7. FAQ
8. Footer

 Design Direction
• Professional and structured
• Trust-building visuals
• Clean academic tone

 Conversion Focus
• Emphasize outcomes and transformation
• Clear enrollment pathways''',
  'Technology & IT': r'''Create a sleek, innovation-driven website for a tech startup or SaaS company.

 Target Audience
• Businesses and tech-forward users
• Seeking efficiency and innovation

 Required Structure
1. Hero – bold innovation statement
2. Product Overview – clear explanation
3. Features → Benefits
4. Integrations / Compatibility
5. Social Proof (logos, metrics)
6. Pricing / Demo CTA
7. FAQ
8. Footer

 Design Direction
• Modern, minimal, slightly futuristic
• Subtle motion and gradients
• High contrast sections

 Conversion Focus
• Clarity over jargon
• Strong demo/signup CTAs''',
  'Blog & Magazine': r'''Create a modern content-focused website for a blog or digital magazine.

 Target Audience
• Content consumers in a defined niche
• Seeking trustworthy, engaging information

 Required Structure
1. Hero – featured article
2. Categories – clear navigation
3. Article Grid – visual and clean
4. Author Section
5. Newsletter Signup
6. Trending / Popular Posts
7. Footer

 Design Direction
• Editorial-style layout
• Clean typography
• Easy reading experience

 Conversion Focus
• Encourage subscriptions
• Increase time-on-site''',
  'Events': r'''Create a dynamic, high-energy website for an event or conference.

 Target Audience
• Attendees, sponsors, partners
• Looking for credibility and clarity

 Required Structure
1. Hero – bold event headline + date/location
2. About the Event
3. Schedule / Agenda
4. Speakers / Performers
5. Sponsors
6. Ticket / Registration CTA
7. FAQ
8. Footer

 Design Direction
• Energetic but structured
• Strong visual hierarchy
• Countdown timer optional

 Conversion Focus
• Increase registrations
• Clear ticket tiers''',
  'Non-profit & Charity': r'''Create a heartfelt, trust-centered website for a nonprofit or charity organization.

 Target Audience
• Donors and volunteers
• Seeking transparency and impact

 Required Structure
1. Hero – mission-driven headline
2. Our Impact – statistics + stories
3. Programs / Initiatives
4. Testimonials / Beneficiary Stories
5. Donation CTA (visible throughout)
6. Volunteer Section
7. FAQ
8. Footer

 Design Direction
• Warm and inspiring
• Authentic photography
• Simple and honest layout

 Conversion Focus
• Build emotional connection
• Make donating effortless''',
  'Restaurants & Food': r'''Create an inviting, appetite-driven website for a restaurant or food brand.

 Target Audience
• Local diners / food lovers
• Seeking experience and convenience

 Required Structure
1. Hero – signature dish imagery
2. Menu Section – clear categories
3. About / Story
4. Reviews / Testimonials
5. Reservations / Online Ordering CTA
6. Location + Hours
7. Footer

 Design Direction
• Rich food photography
• Warm tones
• Clean readable menu layout

 Conversion Focus
• Encourage reservations
• Simplify online ordering''',
  'Real Estate': r'''Create a premium, trust-focused website for a real estate agency or property platform.

 Target Audience
• Buyers, sellers, renters
• Seeking transparency and professionalism

 Required Structure
1. Hero – property search focus
2. Featured Listings
3. Property Detail Pages
4. Agent Profiles
5. Testimonials
6. Inquiry / Contact CTA
7. FAQ
8. Footer

 Design Direction
• Clean and spacious
• High-quality property photography
• Easy filtering system

 Conversion Focus
• Make inquiries frictionless
• Highlight credibility''',
};

/// generateWebsitePrompt — falls back to the Business outline.
String generateWebsitePrompt(String type) => websitePrompts[type] ?? websitePrompts['Business']!;

/// The one-line version — what a chip fills the composer with.
String websiteShortPrompt(String id) => websiteShortPrompts[id] ?? '';

/* ─────────────────────────── MOBILE ─────────────────────────── */

const mobilePlaceholders = <String>[
  /*tr*/ 'Create a modern e-commerce store...',
  /*tr*/ 'Build a food delivery app with real-time tracking...',
  /*tr*/ 'Design a fitness tracking app with workout plans...',
  /*tr*/ 'Build a social media app with messaging features...',
  /*tr*/ 'Make a booking app for restaurants and hotels...',
  /*tr*/ 'Create a news app with personalized content...',
  /*tr*/ 'Design a music streaming app with playlists...',
];

const appTypes = <BuilderTypeChip>[
  BuilderTypeChip(id: 'E-commerce', label: /*tr*/ 'E-commerce', icon: LucideIcons.palette),
  BuilderTypeChip(id: 'Education & Learning', label: /*tr*/ 'Education & Learning', icon: LucideIcons.graduationCap),
  BuilderTypeChip(id: 'Blog & Magazine', label: /*tr*/ 'Blog & Magazine', icon: LucideIcons.newspaper),
  BuilderTypeChip(id: 'Real Estate', label: /*tr*/ 'Real Estate', icon: LucideIcons.smartphone),
  BuilderTypeChip(id: 'Business & Services', label: /*tr*/ 'Business', icon: LucideIcons.briefcase),
  BuilderTypeChip(id: 'Health & Wellness', label: /*tr*/ 'Health & Wellness', icon: LucideIcons.hospital),
  BuilderTypeChip(id: 'Travel & Local', label: /*tr*/ 'Travel & Local', icon: LucideIcons.globe),
  BuilderTypeChip(id: 'Entertainment & Media', label: /*tr*/ 'Entertainment & Media', icon: LucideIcons.ticket),
  BuilderTypeChip(id: 'Non-profit & Charity', label: /*tr*/ 'Non-profit & Charity', icon: LucideIcons.ticket),
  BuilderTypeChip(id: 'Portfolio & Personal', label: /*tr*/ 'Portfolio & Personal', icon: LucideIcons.palette),
  BuilderTypeChip(id: 'Sports & Fitness', label: /*tr*/ 'Sports & Fitness', icon: LucideIcons.palette),
];

const appShortPrompts = <String, String>{
  'E-commerce': /*tr*/ 'Build an e-commerce app with a product catalog, cart and checkout',
  'Education & Learning': /*tr*/ 'Build a learning app with courses, progress tracking and quizzes',
  'Blog & Magazine': /*tr*/ 'Build a magazine app with a personalized feed and offline reading',
  'Real Estate': /*tr*/ 'Build a property app with listings, virtual tours and viewing bookings',
  'Business & Services': /*tr*/ 'Build a services app with online booking, invoicing and client records',
  'Health & Wellness': /*tr*/ 'Build a health app with a doctor directory, daily logging and telemedicine',
  'Travel & Local': /*tr*/ 'Build a travel app with bookings, an itinerary planner and local discovery',
  'Entertainment & Media': /*tr*/ 'Build a media app with streaming, live events and in-app ticketing',
  'Non-profit & Charity': /*tr*/ 'Build a charity app with donations, campaigns and a volunteer hub',
  'Portfolio & Personal': /*tr*/ 'Build a personal portfolio app with projects, testimonials and a digital CV',
  'Sports & Fitness': /*tr*/ 'Build a fitness app with workout plans, GPS tracking and challenges',
};

/// The full brief per app type (APP_TYPES[].description).
const appTypeDescriptions = <String, String>{
  'E-commerce': 'Build a full-stack E-commerce mobile app. The app must include: a structured product catalog with categories, subcategories, high-res images, variants (size/color), and detailed descriptions; a smart search with filters (price, rating, brand, availability) and sort options; a persistent shopping cart with quantity management and saved-for-later items; a secure multi-step checkout supporting cards, mobile money, and buy-now-pay-later options; real-time order status and delivery tracking with a map view; a customer wishlist and product sharing feature; a review and photo-upload system for verified buyers; and a seller/admin panel for inventory and order management. Use a vibrant retail UI with promotional banners, flash sale countdowns, and a fast, seamless checkout experience.',
  'Education & Learning': 'Build a full-stack Education & E-Learning mobile app. The app must include: an instructor dashboard for creating, organizing, and publishing courses with video lessons, PDFs, and assignments; a student dashboard with enrolled courses, progress tracking (percentage complete, last activity), and a study streak system; interactive quizzes with multiple choice, true/false, and open-ended formats plus auto-grading; a certification engine that generates and emails completion certificates; a live class scheduler with in-app video sessions and attendance tracking; and a messaging system for student-instructor Q&A threads. Use a motivating, clean UI with progress bars, achievement badges, and a categorized course discovery feed.',
  'Blog & Magazine': 'Build a full-stack Blog & Digital Magazine mobile app. The app must include: a rich-text article editor for writers supporting images, videos, embeds, and formatting; a reader-facing feed with categorized articles, trending topics, and an AI-powered \'For You\' personalization engine; a tagging and category system for organized content discovery; a commenting, reaction (like/share/save), and nested reply system for reader engagement; a bookmarks and personal reading list feature with offline reading support; author profile pages with follower counts and published article history; and push notifications for new posts from followed authors or topics. Use a clean editorial UI with beautiful typography, dark mode support, and immersive full-screen article reading.',
  'Real Estate': 'Build a full-stack Real Estate mobile app. The app must include: a verified property listing system with photo galleries, video walkthroughs, floor plans, and key details (price, size, bedrooms, amenities); an immersive 360° virtual tour viewer; an advanced search with filters for price range, property type, location radius, and features; a built-in mortgage and affordability calculator; agent profiles with credentials, listing history, and a direct in-app chat/call feature; a property comparison tool; and an appointment scheduler for physical or virtual viewings with calendar confirmation. Use a professional, trust-building UI with map-based listing views, saved searches, and real-time listing alerts.',
  'Business & Services': 'Build a full-stack Business & Professional Services mobile app. The app must include: a public-facing service catalog with descriptions, pricing, and availability; an online booking and scheduling system with automated confirmation and reminder notifications; a client profile manager storing contact info, service history, and notes; an invoicing module that auto-generates branded invoices, tracks payment status, and supports online payments (Stripe/PayPal); an internal team task board with assignment, deadlines, and status updates; a business analytics dashboard showing revenue, bookings, and client retention; and a live customer support chat widget. Use a polished, corporate UI with a sidebar navigation, data tables, and a neutral professional color palette.',
  'Health & Wellness': 'Build a full-stack Health & Wellness mobile app. The app must include: a user onboarding flow with health profile setup (age, weight, conditions, goals); a doctor directory with specialty filters, ratings, and one-tap appointment booking with calendar sync; a daily health journal for logging symptoms, mood, water intake, sleep, and vitals (heart rate, blood pressure); a personalized fitness and diet plan generator based on user profile; a medication tracker with customizable push notification reminders; and a telemedicine module with in-app video/audio consultation, prescription upload, and post-session notes. Use a clean medical UI with a calming blue-white color scheme, bottom tab navigation, and role-based access for patients and doctors.',
  'Travel & Local': 'Build a full-stack Travel & Local Discovery mobile app. The app must include: a home feed with trending destinations and personalized recommendations; a hotel and flight search engine with filters (price, rating, dates) and a secure booking and payment flow; a drag-and-drop itinerary planner where users can add, reorder, and schedule activities by day; a \'Discover Local\' section featuring restaurants, attractions, and hidden gems powered by location services; an interactive map view with real-time navigation, place pins, and user-generated reviews; and offline access to saved itineraries and destination guides. Use a vibrant, wanderlust-inspired UI with card-based layouts, map integrations, and smooth transitions.',
  'Entertainment & Media': 'Build a full-stack Entertainment & Media mobile app. The app must include: an on-demand content library with categories, search, and a video/audio streaming player with quality controls; a live events section with countdowns, location details, and lineup information; an in-app ticketing system with seat map selection, QR code ticket delivery, and order history; a user review and star-rating system for content and events; an AI-driven recommendation engine based on watch/listen history and preferences; and a social layer where users can share content, post reactions, and follow other fans. Use a bold, dark-themed entertainment UI with cinematic hero banners, horizontal scroll carousels, and smooth media playback transitions.',
  'Non-profit & Charity': 'Build a full-stack Non-Profit & Charity mobile app. The app must include: a secure donation portal supporting one-time and recurring contributions via card and mobile money with auto-generated receipts; active fundraising campaign pages with goals, progress bars, donor counts, and shareable links; a volunteer hub with open opportunity listings, shift sign-ups, hour tracking, and confirmation emails; an event management module for charity drives, galas, and community events with RSVP and reminders; a real-time impact dashboard showing total funds raised, projects funded, and beneficiaries reached; and a community forum for supporters to connect, share stories, and post updates. Use a warm, hope-inspiring UI with bold campaign imagery, transparent financial reporting, and emotional storytelling layouts.',
  'Portfolio & Personal': 'Build a full-stack Personal Portfolio & Brand mobile app. The app must include: a visually rich portfolio section showcasing projects with cover images, descriptions, tech stack used, live links, and case study write-ups; an interactive skills and career timeline with experience levels and endorsements; a client testimonials carousel with star ratings and client details; a contact and project inquiry form with email notification routing; an integrated blog section for sharing insights and thought leadership; a downloadable/shareable digital CV; and social media profile links. The app should reflect a strong personal brand identity with the owner\'s name, tagline, avatar, and custom color palette. Use a sleek, modern UI with full-screen hero sections, smooth animations, and a mobile-first responsive layout.',
  'Sports & Fitness': 'Build a full-stack Sports & Fitness mobile app. The app must include: a personalized workout plan builder with exercise library (video demos, sets, reps, rest timers) filtered by goal, fitness level, and equipment; GPS-powered activity tracking for runs, cycling, and outdoor sessions with live stats (pace, distance, calories, route map); a daily nutrition guide with macro targets, meal logging, a food database, and calorie balance tracking; a visual progress tracker with body measurement history, milestone badges, and before/after photo comparisons; team and friend challenges with a live leaderboard; a social feed for sharing workouts, achievements, and motivational posts; and coach/trainer profiles with session booking. Use an energetic, high-contrast UI with dark backgrounds, bold typography, and animated stat cards.',
};

String mobileShortPrompt(String id) => appShortPrompts[id] ?? '';

/* ─────────────────────────── FUNNEL ─────────────────────────── */

const funnelPlaceholders = <String>[
  /*tr*/ 'Build a funnel that sells my online course...',
  /*tr*/ 'Create a lead magnet funnel for my free ebook...',
  /*tr*/ 'Make a webinar sign-up funnel for my coaching business...',
  /*tr*/ 'Design a product launch funnel with an upsell...',
  /*tr*/ 'Build a book-a-call funnel for my consulting firm...',
];

const funnelTypes = <BuilderTypeChip>[
  BuilderTypeChip(id: 'lead-magnet', label: /*tr*/ 'Lead Magnet', icon: LucideIcons.magnet),
  BuilderTypeChip(id: 'sales', label: /*tr*/ 'Sales Funnel', icon: LucideIcons.shoppingCart),
  BuilderTypeChip(id: 'webinar', label: /*tr*/ 'Webinar', icon: LucideIcons.video),
  BuilderTypeChip(id: 'launch', label: /*tr*/ 'Product Launch', icon: LucideIcons.rocket),
  BuilderTypeChip(id: 'book-call', label: /*tr*/ 'Book a Call', icon: LucideIcons.calendarCheck),
];

const funnelShortPrompts = <String, String>{
  'lead-magnet': /*tr*/ 'Build a lead magnet funnel with an opt-in page and a thank you page',
  'sales': /*tr*/ 'Build a sales funnel with a sales page, checkout, an upsell and a thank you page',
  'webinar': /*tr*/ 'Build a webinar funnel with a sign-up page, a confirmation page and a replay offer',
  'launch': /*tr*/ 'Build a product launch funnel with a waitlist page, a sales page and checkout',
  'book-call': /*tr*/ 'Build a funnel that gets people to book a call, with a landing page and a booking form',
};

String funnelShortPrompt(String id) => funnelShortPrompts[id] ?? '';
