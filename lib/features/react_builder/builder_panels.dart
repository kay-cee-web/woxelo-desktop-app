import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'builder_chrome.dart';
import 'panels/activity_panel.dart';
import 'panels/app/app_builds_panel.dart';
import 'panels/app/app_settings_panel.dart';
import 'panels/funnel/funnel_people_panels.dart';
import 'panels/funnel/funnel_stats_panel.dart';
import 'panels/funnel/funnel_steps_panel.dart';
import 'panels/payments_panel.dart';
import 'panels/settings_panel.dart';
import 'panels/submissions_panel.dart';
import 'panels/theme_panel.dart';
import 'panels/tracking_panel.dart';
import 'panels/versions_panel.dart';
import 'react_builder_api.dart';

/// The Quick Actions sections of each React builder, in the web's order.
///
/// Websites and funnels (ReactWebBuilder.jsx): Colour theme, the product's own
/// panels, settings, tracking, version history, activity. Apps
/// (react-app-builder/[slug]/page.jsx) follow the backend's Settings drawer.
List<BuilderSection> builderSectionsFor(ReactProduct product) => switch (product) {
  ReactProduct.site => [
    _theme,
    _payments,
    _submissions(/*tr*/ 'Form submissions'),
    _settings(/*tr*/ 'Site settings', /*tr*/ 'Site name'),
    _tracking(/*tr*/ 'Tracking and analytics'),
    _versions(/*tr*/ 'Version history'),
    _activity,
  ],
  ReactProduct.funnel => [
    _theme,
    _section('steps', /*tr*/ 'Funnel steps', LucideIcons.listOrdered, (p) => ReactFunnelStepsPanel(panel: p)),
    _section('stats', /*tr*/ 'Funnel stats', LucideIcons.chartBar, (p) => ReactFunnelStatsPanel(panel: p)),
    _payments,
    _section('customers', /*tr*/ 'Customers', LucideIcons.users, (p) => ReactFunnelCustomersPanel(panel: p)),
    _section('orders', /*tr*/ 'Orders', LucideIcons.shoppingBag, (p) => ReactFunnelOrdersPanel(panel: p)),
    _settings(/*tr*/ 'Funnel settings', /*tr*/ 'Funnel name'),
    _tracking(/*tr*/ 'Tracking and analytics'),
    _versions(/*tr*/ 'Version history'),
    _activity,
  ],
  ReactProduct.app => [
    _section('info', /*tr*/ 'App Info', LucideIcons.settings, (p) => AppSettingsPanel(panel: p, tabs: const ['info'])),
    _section('aso', /*tr*/ 'Store Listing (ASO)', LucideIcons.sparkles, (p) => AppSettingsPanel(panel: p, tabs: const ['store'])),
    _section('credentials', /*tr*/ 'Push & Credentials', LucideIcons.bell,
        (p) => AppSettingsPanel(panel: p, tabs: const ['push', 'ios'])),
    _section('admob', 'AdMob', LucideIcons.megaphone, (p) => AppSettingsPanel(panel: p, tabs: const ['admob'])),
    _tracking(/*tr*/ 'Analytics & Pixels'),
    _payments,
    _section('builds', /*tr*/ 'Build & Download', LucideIcons.package, (p) => AppBuildsPanel(panel: p)),
    _versions(/*tr*/ 'Version History'),
    _submissions(/*tr*/ 'Form Entries'),
    _section('details', /*tr*/ 'App name & description', LucideIcons.slidersHorizontal,
        (p) => ReactSettingsPanel(panel: p, title: /*tr*/ 'App details', nameLabel: /*tr*/ 'App name', basicOnly: true)),
    _theme,
    _activity,
  ],
};

BuilderSection _section(String key, String label, IconData icon, Widget Function(BuilderPanelContext panel) build) =>
    BuilderSection(key: key, label: label, icon: icon, builder: (context, panel) => build(panel));

final _theme = _section('theme', /*tr*/ 'Colour theme', LucideIcons.palette, (p) => ReactThemePanel(panel: p));
final _activity = _section('activity', /*tr*/ 'Activity logs', LucideIcons.scrollText, (p) => ReactActivityPanel(panel: p));
final _payments = _section('payments', /*tr*/ 'Payments', LucideIcons.creditCard, (p) => ReactPaymentsPanel(panel: p));
BuilderSection _submissions(String label) =>
    _section('submissions', label, LucideIcons.inbox, (p) => ReactSubmissionsPanel(panel: p));
BuilderSection _settings(String title, String nameLabel) =>
    _section('settings', title, LucideIcons.settings, (p) => ReactSettingsPanel(panel: p, title: title, nameLabel: nameLabel));
BuilderSection _tracking(String label) => _section('tracking', label, LucideIcons.activity, (p) => ReactTrackingPanel(panel: p));
BuilderSection _versions(String label) => _section('versions', label, LucideIcons.history, (p) => ReactVersionsPanel(panel: p));
