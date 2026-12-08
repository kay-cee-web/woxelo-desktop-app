import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';

/// One row in the sidebar. A row has either a [path] or [children].
class NavItem {
  const NavItem({required this.label, this.icon, this.path, this.tag, this.children = const []});

  final String label;
  final IconData? icon;
  final String? path;
  final String? tag;
  final List<NavItem> children;

  bool get isGroup => children.isNotEmpty;

  /// Whether [location] is this row or anything under it.
  bool matches(String location) {
    if (path != null) {
      if (path == '/') return location == '/';
      if (location == path || location.startsWith('$path/')) return true;
    }
    return children.any((c) => c.matches(location));
  }
}

/// The sidebar, mirroring `menuItems` in the web Sidebar.jsx.
List<NavItem> sidebarItems({required bool canCreateTemplate}) => [
      const NavItem(label: /*tr*/ 'Home', icon: LucideIcons.layoutGrid, path: '/'),
      const NavItem(label: /*tr*/ 'Projects', icon: LucideIcons.code, path: '/react-projects'),
      const NavItem(label: /*tr*/ 'Projects', icon: LucideIcons.folderKanban, path: '/all-projects', tag: /*tr*/ 'Old'),
      const NavItem(label: /*tr*/ 'Templates', icon: LucideIcons.layoutTemplate, path: '/templates'),
      const NavItem(label: /*tr*/ 'Content', icon: LucideIcons.fileText, children: [
        NavItem(label: /*tr*/ 'Courses', icon: LucideIcons.graduationCap, path: '/course-management'),
        NavItem(label: /*tr*/ 'Blog Posts', icon: LucideIcons.fileText, path: '/blog-post-management'),
        NavItem(label: /*tr*/ 'Real Estate Listings', icon: LucideIcons.house, path: '/real-estate-management'),
        NavItem(label: /*tr*/ 'Products', icon: LucideIcons.shoppingBag, path: '/product-management'),
      ]),
      const NavItem(label: /*tr*/ 'Tools', icon: LucideIcons.toolbox, children: [
        NavItem(label: /*tr*/ 'Live Chat', icon: LucideIcons.messageCircle, path: '/livechat'),
        NavItem(label: /*tr*/ 'Full Website Audit', icon: LucideIcons.search, path: '/full-website-audit'),
        NavItem(label: /*tr*/ 'Email Marketing', icon: LucideIcons.mail, children: [
          NavItem(label: /*tr*/ 'Mail Accounts (SMTP)', path: '/mail-accounts'),
          NavItem(label: /*tr*/ 'Contact Lists', path: '/contact-lists'),
          NavItem(label: /*tr*/ 'Email Campaigns', path: '/email-campaigns'),
          NavItem(label: /*tr*/ 'Email Automation', path: '/email-automation'),
        ]),
        NavItem(label: /*tr*/ 'ADA Compliance', icon: LucideIcons.shield, path: '/ada-compliance'),
        NavItem(label: /*tr*/ 'Integrations', icon: LucideIcons.workflow, path: '/integrations'),
      ]),
      if (canCreateTemplate)
        const NavItem(label: /*tr*/ 'Template Builder', icon: LucideIcons.layoutTemplate, children: [
          NavItem(label: /*tr*/ 'Website Templates', icon: LucideIcons.chevronsLeftRightEllipsis, path: '/website-template'),
          NavItem(label: /*tr*/ 'Mobile App Templates', icon: LucideIcons.tabletSmartphone, path: '/mobile-app-template'),
          NavItem(label: /*tr*/ 'Sales Funnel Templates', icon: LucideIcons.funnel, path: '/funnel-template'),
        ]),
    ];

/// The pop-up above the avatar (profileMenuItems in Sidebar.jsx). Team
/// Members needs an active workspace, which arrives with the workspace module.
const profileMenuItems = [
  NavItem(label: /*tr*/ 'My Account', icon: LucideIcons.userCog, path: '/settings'),
  NavItem(label: /*tr*/ 'Gallery', icon: LucideIcons.image, path: '/gallery'),
  NavItem(label: /*tr*/ 'Resell', icon: LucideIcons.shoppingBag, path: '/resell'),
  NavItem(label: /*tr*/ 'Plans and Billing', icon: LucideIcons.wallet, path: '/settings/plans-billing'),
  NavItem(label: /*tr*/ 'Tutorial Videos', icon: LucideIcons.video, path: '/tutorial-videos'),
  NavItem(label: /*tr*/ 'Community and Support', icon: LucideIcons.headphones, path: '/community-and-support'),
];

/// Screens still served by the web app, with the web path they open.
///
/// Each entry becomes a route that explains the screen is coming to desktop
/// and offers to open it in the browser meanwhile. Delete an entry here when
/// its native screen lands and register the real route in app_router.dart.
/// Mark [title] and [blurb] with `/*tr*/`: PendingScreen translates them.
class PendingScreenInfo {
  const PendingScreenInfo(this.title, this.icon, {this.webPath, this.blurb});

  final String title;
  final IconData icon;

  /// The web route, when it differs from the desktop route.
  final String? webPath;
  final String? blurb;

  String webPathFor(String path) => webPath ?? path;
}

const pendingScreens = <String, PendingScreenInfo>{
};

/// The title shown in the top bar for a location.
/// Translated; the registry itself keeps the English titles.
String titleFor(String location) =>
    (nativeScreens[location] ?? pendingScreens[location]?.title ?? nativeSubScreenTitle(location))?.tr ?? 'Woxelo';

/// Native screens whose web path ends in an id (`/ada-compliance/code/12`),
/// keyed by the path before the id, with their top-bar titles.
const nativeSubScreens = {
  '/ada-compliance/code/': /*tr*/ 'ADA Compliance',
  '/ada-compliance/settings/': /*tr*/ 'ADA Compliance',
  '/livechat/messages/': /*tr*/ 'Live Chat',
  '/livechat/settings/': /*tr*/ 'Live Chat',
  '/livechat/code/': /*tr*/ 'Live Chat',
  '/livechat/help-vault/': /*tr*/ 'Live Chat',
  '/tutorial-videos/': /*tr*/ 'Tutorial Videos',
  '/auto-pilot/': /*tr*/ 'Autopilot',
  '/workspace/': /*tr*/ 'Workspace',
  '/contacts/': /*tr*/ 'Contacts',
  '/website-statistics/': /*tr*/ 'Analytics',
  '/invite/': /*tr*/ 'Workspace Invite',
};

/// The title of the id-bearing native screen at [location], if it is one.
String? nativeSubScreenTitle(String location) {
  for (final e in nativeSubScreens.entries) {
    if (location.startsWith(e.key) && location.length > e.key.length && !location.substring(e.key.length).contains('/')) {
      return e.value;
    }
  }
  return null;
}

/// Screens ported natively, keyed by web path, with their top-bar titles.
/// AppLinks opens these in the app; each needs a matching route.
const nativeScreens = {
  '/': /*tr*/ 'Home',
  '/react-projects': /*tr*/ 'Projects',
  '/all-projects': /*tr*/ 'All Projects',
  '/create-email-campaign': /*tr*/ 'Create Email Campaign',
  '/email-campaign-templates': /*tr*/ 'Email Templates',
  '/auto-pilot': /*tr*/ 'Autopilot',
  '/auto-pilot/all': /*tr*/ 'All Autopilots',
  '/settings': /*tr*/ 'My Account',
  '/settings/plans-billing': /*tr*/ 'Plans and Billing',
  '/product-management': /*tr*/ 'Products',
  '/products-categories': /*tr*/ 'Product Categories',
  '/blog-post-management': /*tr*/ 'Blog Posts',
  '/blog-post-categories': /*tr*/ 'Blog Categories',
  '/real-estate-management': /*tr*/ 'Real Estate Listings',
  '/real-estate-categories': /*tr*/ 'Real Estate Categories',
  '/course-management': /*tr*/ 'Courses',
  '/course-category': /*tr*/ 'Course Categories',
  '/gallery': /*tr*/ 'Gallery',
  '/integrations': /*tr*/ 'Integrations',
  '/full-website-audit': /*tr*/ 'Full Website Audit',
  '/ada-compliance': /*tr*/ 'ADA Compliance',
  '/mail-accounts': /*tr*/ 'Mail Accounts (SMTP)',
  '/contact-lists': /*tr*/ 'Contact Lists',
  '/email-campaigns': /*tr*/ 'Email Campaigns',
  '/email-automation': /*tr*/ 'Email Automation',
  '/livechat': /*tr*/ 'Live Chat',
  '/chat-widgets': /*tr*/ 'Chat Widgets',
  '/tutorial-videos': /*tr*/ 'Tutorial Videos',
  '/resell': /*tr*/ 'Resell',
  '/templates': /*tr*/ 'Templates',
  '/website-template': /*tr*/ 'Website Templates',
  '/mobile-app-template': /*tr*/ 'Mobile App Templates',
  '/funnel-template': /*tr*/ 'Sales Funnel Templates',
  '/community-and-support': /*tr*/ 'Community and Support',
};

/// Native screens drawn full-window, outside the sidebar shell (the web's
/// SupportPageShell pages). AppLinks pushes these so their Back button can
/// return to wherever the user came from.
const standaloneScreens = {'/community-and-support', '/help-center', '/documentation', '/website-builder-mode', '/legal-pages-interface'};

/// Standalone screens whose path ends in one slug (`/legal/<slug>`).
const standalonePrefixes = {
  '/legal/',
  '/email-editor/',
  '/react-site-builder/',
  '/react-app-builder/',
  '/react-funnel-builder/',
  '/website-editor/',
  '/mobile-editor/',
  '/email-visual-editor/',
  '/react-app-converter/',
  '/legal-page-builder/',
};

/// Leaves under a prefix that stay on the web: the builders' pre-project
/// chat (`/react-site-builder/new`), which the desktop runs from Home instead.
const _webLeaves = {'new'};

/// Standalone sections with nested pages (`/help-center/post/5`,
/// `/documentation/website/templates`).
const standaloneTrees = {'/help-center/', '/documentation/'};

/// Whether [path] is a full-window screen outside the shell.
bool isStandalone(String path) =>
    standaloneScreens.contains(path) ||
    standalonePrefixes.any((p) => path.startsWith(p) && path.length > p.length && !path.substring(p.length).contains('/') &&
            !_webLeaves.contains(path.substring(p.length))) ||
    standaloneTrees.any((p) => path.startsWith(p) && path.length > p.length);
