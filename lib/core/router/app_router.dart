import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/analytics/website_statistics_screen.dart';
import '../../features/auth/auth_controller.dart';
import '../storage/session_store.dart';
import '../config/app_config.dart';
import '../i18n/i18n.dart';
import '../../features/auth/screens/login_screen.dart';
import '../../features/auth/screens/password_reset_screens.dart';
import '../../features/auth/screens/signup_screen.dart';
import '../../features/auth/screens/verify_code_screen.dart';
import '../../features/content/blog/blog_categories_screen.dart';
import '../../features/content/blog/blog_posts_screen.dart';
import '../../features/content/courses/course_categories_screen.dart';
import '../../features/content/courses/courses_screen.dart';
import '../../features/content/products/product_categories_screen.dart';
import '../../features/content/real_estate/real_estate_categories_screen.dart';
import '../../features/content/real_estate/real_estate_listings_screen.dart';
import '../../features/content/products/products_screen.dart';
import '../../features/gallery/gallery_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/autopilot/all_autopilots_screen.dart';
import '../../features/autopilot/autopilot_chat_screen.dart';
import '../../features/autopilot/autopilot_home_screen.dart';
import '../../features/legal/legal_document_screen.dart';
import '../../features/projects/all_projects_screen.dart';
import '../../features/projects/projects_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/shell/app_shell.dart';
import '../../features/tools/ada/ada_code_screen.dart';
import '../../features/tools/ada/ada_compliance_screen.dart';
import '../../features/tools/ada/ada_settings_screen.dart';
import '../../features/tools/audit/full_website_audit_screen.dart';
import '../../features/tools/email/contact_list_contacts_screen.dart';
import '../../features/tools/email/contact_lists_screen.dart';
import '../../features/tools/email/create_email_campaign_screen.dart';
import '../../features/tools/email/email_campaign_templates_screen.dart';
import '../../features/tools/email/email_editor_screen.dart';
import '../../features/tools/email/email_automation_screen.dart';
import '../../features/tools/email/email_campaigns_screen.dart';
import '../../features/tools/email/mail_accounts_screen.dart';
import '../../features/tools/integrations/integrations_screen.dart';
import '../../features/tools/livechat/chat_widgets_screen.dart';
import '../../features/tools/livechat/livechat_code_screen.dart';
import '../../features/tools/livechat/livechat_help_vault_screen.dart';
import '../../features/tools/livechat/livechat_messages_screen.dart';
import '../../features/tools/livechat/livechat_screen.dart';
import '../../features/tools/livechat/livechat_settings_screen.dart';
import '../../features/shell/nav_registry.dart';
import '../../features/shell/pending_screen.dart';
import '../../features/shell/splash_screen.dart';
import '../../features/resell/resell_screen.dart';
import '../../features/support/community_support_screen.dart';
import '../../features/support/docs_screen.dart';
import '../../features/support/help_center_screen.dart';
import '../../features/support/tutorial_videos_screen.dart';
import '../../features/templates/template_manager_screen.dart';
import '../../features/workspace/invite_accept_screen.dart';
import '../../features/workspace/workspace_screen.dart';
import '../../features/templates/templates_screen.dart';
import '../../features/react_builder/react_builder_api.dart' show ReactProduct;
import '../../features/react_builder/react_builder_screen.dart';
import '../../features/app_converter/app_converter_screen.dart';
import '../../features/editors/hosted_editor_screen.dart';
import '../../features/legal_builder/legal_page_builder_screen.dart';
import '../../features/legal_builder/legal_pages_screen.dart';
import '../../features/website_builder/website_builder_screen.dart';

/// Routes that work without a session. Paths match the web app's.
const _publicPaths = {
  '/login',
  '/signup',
  '/verify-code',
  '/forgot-password',
  '/verify-reset-password',
  '/reset-password',
};

/// Bridges Riverpod auth state to go_router's refresh signal.
class _AuthListenable extends ChangeNotifier {
  _AuthListenable(Ref ref) {
    ref.listen(authControllerProvider, (_, _) => notifyListeners());
  }
}

/// Page changes inside the shell are instant, as in a desktop app; there is
/// no slide animation between sidebar destinations.
Page<void> _page(GoRouterState state, Widget child) => NoTransitionPage(key: state.pageKey, child: child);

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _AuthListenable(ref);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: '/',
    refreshListenable: refresh,
    redirect: (context, state) {
      final auth = ref.read(authControllerProvider);
      final path = state.uri.path;

      // Still checking the stored token.
      if (auth.isLoading && !auth.hasValue) return path == '/splash' ? null : '/splash';

      // A saved login the server could not be asked about (offline at launch,
      // common on mobile data): wait on the splash with a retry rather than
      // sending the person to sign in again.
      if (auth.hasError && !auth.hasValue && ref.read(sessionStoreProvider).token != null) {
        return path == '/splash' ? null : '/splash';
      }

      final signedIn = auth.value != null;
      final public = _publicPaths.contains(path);

      if (!signedIn) {
        // A launch-time network failure leaves no user; the login screen then
        // lets the person retry by signing in.
        if (public) return null;
        // Like the web's dashboard guard: remember where they were going
        // (an invite, a deep page) and return there after signing in.
        final target = state.uri.toString();
        return path == '/' ? '/login' : '/login?redirect=${Uri.encodeComponent(target)}';
      }
      if (public || path == '/splash') {
        final back = state.uri.queryParameters['redirect'] ?? '';
        return back.startsWith('/') && !back.startsWith('//') ? back : AppConfig.initialLocation;
      }
      return null;
    },
    routes: [
      GoRoute(path: '/splash', pageBuilder: (_, s) => _page(s, const SplashScreen())),
      GoRoute(path: '/login', pageBuilder: (_, s) => _page(s, const LoginScreen())),
      GoRoute(path: '/signup', pageBuilder: (_, s) => _page(s, const SignupScreen())),
      GoRoute(
        path: '/verify-code',
        pageBuilder: (_, s) => _page(
          s,
          VerifyCodeScreen(
            email: s.uri.queryParameters['email'] ?? '',
            userId: int.tryParse(s.uri.queryParameters['userId'] ?? ''),
          ),
        ),
      ),
      GoRoute(path: '/forgot-password', pageBuilder: (_, s) => _page(s, const ForgotPasswordScreen())),
      GoRoute(
        path: '/verify-reset-password',
        redirect: (_, s) => (s.uri.queryParameters['email'] ?? '').isEmpty ? '/forgot-password' : null,
        pageBuilder: (_, s) => _page(s, VerifyResetCodeScreen(email: s.uri.queryParameters['email']!)),
      ),
      GoRoute(
        path: '/reset-password',
        redirect: (_, s) {
          final q = s.uri.queryParameters;
          return (q['email'] ?? '').isEmpty || (q['code'] ?? '').isEmpty ? '/forgot-password' : null;
        },
        pageBuilder: (_, s) => _page(
          s,
          ResetPasswordScreen(email: s.uri.queryParameters['email']!, code: s.uri.queryParameters['code']!),
        ),
      ),
      GoRoute(
        path: '/community-and-support',
        pageBuilder: (_, s) =>
            _page(s, CommunitySupportScreen(project: s.uri.queryParameters['project'] ?? '')),
      ),
      // Help Center and Documentation: standalone support pages, outside the shell.
      GoRoute(
        path: '/help-center',
        pageBuilder: (_, s) => _page(s, HelpCenterScreen(query: s.uri.queryParameters['q'])),
      ),
      GoRoute(
        path: '/help-center/category/:id',
        pageBuilder: (_, s) => _page(s, HelpCenterCategoryScreen(id: s.pathParameters['id']!)),
      ),
      GoRoute(
        path: '/help-center/post/:id',
        pageBuilder: (_, s) => _page(s, HelpCenterPostScreen(id: s.pathParameters['id']!)),
      ),
      GoRoute(
        path: '/documentation',
        pageBuilder: (_, s) => _page(s, DocumentationScreen(slug: DocumentationScreen.slugFromPath(s.uri.path))),
        routes: [
          for (final p in [':a', ':a/:b', ':a/:b/:c'])
            GoRoute(
              path: p,
              pageBuilder: (_, s) =>
                  _page(s, DocumentationScreen(slug: DocumentationScreen.slugFromPath(s.uri.path))),
            ),
        ],
      ),
      // The email editor is full-window on the web too (no dashboard).
      GoRoute(
        path: '/email-editor/:slug',
        pageBuilder: (_, s) => _page(
          s,
          Scaffold(
            body: EmailEditorScreen(slug: s.pathParameters['slug']!, type: s.uri.queryParameters['type'] ?? ''),
          ),
        ),
      ),
      // A published legal document: bare, outside the shell.
      GoRoute(
        path: '/legal/:slug',
        pageBuilder: (_, s) => _page(s, LegalDocumentScreen(slug: s.pathParameters['slug']!)),
      ),
      // The web's hosted HTML editors, in WebView2.
      for (final (path, editor) in [('/website-editor', HostedEditor.website), ('/mobile-editor', HostedEditor.mobile), ('/email-visual-editor', HostedEditor.email)])
        GoRoute(
          path: '$path/:slug',
          pageBuilder: (_, s) => _page(
            s,
            HostedEditorScreen(editor: editor, slug: s.pathParameters['slug']!, type: s.uri.queryParameters['type']),
          ),
        ),
      // The older HTML website builder names its site in the query.
      GoRoute(
        path: '/website-builder-mode',
        pageBuilder: (_, s) {
          final q = s.uri.queryParameters;
          return _page(
            s,
            WebsiteBuilderScreen(
              key: ValueKey('website:${q['type']}:${q['slug']}'),
              slug: q['slug'] ?? '',
              type: q['type'],
              isNew: q['new'] == '1',
            ),
          );
        },
      ),
      GoRoute(
        path: '/react-app-converter/:slug',
        pageBuilder: (_, s) => _page(
          s,
          AppConverterScreen(key: ValueKey('converter:${s.pathParameters['slug']}'), slug: s.pathParameters['slug']!),
        ),
      ),
      GoRoute(path: '/legal-pages-interface', pageBuilder: (_, s) => _page(s, const LegalPagesScreen())),
      GoRoute(
        path: '/legal-page-builder/:slug',
        pageBuilder: (_, s) => _page(
          s,
          LegalPageBuilderScreen(
            key: ValueKey('legal:${s.pathParameters['slug']}'),
            slug: s.pathParameters['slug']!,
            type: s.uri.queryParameters['type'],
            fromTemplate: s.uri.queryParameters['fromTemplate'] == '1',
          ),
        ),
      ),
      // The React builders fill the window, as on the web.
      for (final product in ReactProduct.values)
        GoRoute(
          path: '${product.builderPath}/:slug',
          pageBuilder: (_, s) => _page(
            s,
            ReactBuilderScreen(
              key: ValueKey('${product.name}:${s.pathParameters['slug']}'),
              product: product,
              slug: s.pathParameters['slug']!,
              initialPanel: s.uri.queryParameters['panel'],
            ),
          ),
        ),
      ShellRoute(
        builder: (context, state, child) => AppShell(location: state.uri.path, child: child),
        routes: [
          GoRoute(path: '/', pageBuilder: (_, s) => _page(s, const HomeScreen())),
          GoRoute(path: '/react-projects', pageBuilder: (_, s) => _page(s, const ProjectsScreen())),
          GoRoute(path: '/auto-pilot', pageBuilder: (_, s) => _page(s, const AutopilotHomeScreen())),
          GoRoute(path: '/auto-pilot/all', pageBuilder: (_, s) => _page(s, const AllAutopilotsScreen())),
          GoRoute(
            path: '/auto-pilot/:slug',
            pageBuilder: (_, s) {
              final q = s.uri.queryParameters;
              return _page(
                s,
                AutopilotChatScreen(
                  // A new slug is a new conversation.
                  key: ValueKey(s.pathParameters['slug']),
                  slug: s.pathParameters['slug']!,
                  isNew: q['new'] == '1',
                  seedId: q['id'],
                  seedName: q['name'],
                  seedColorIdx: int.tryParse(q['colorIdx'] ?? ''),
                  prompt: q['prompt'],
                ),
              );
            },
          ),
          GoRoute(path: '/all-projects', pageBuilder: (_, s) => _page(s, const AllProjectsScreen())),
          GoRoute(
            path: '/settings',
            pageBuilder: (_, s) => _page(s, SettingsScreen(tab: s.uri.queryParameters['tab'])),
          ),
          // The profile menu's Plans and Billing entry: the settings tab.
          GoRoute(path: '/settings/plans-billing', redirect: (_, _) => '/settings?tab=plans-billing'),
          GoRoute(path: '/product-management', pageBuilder: (_, s) => _page(s, const ProductsScreen())),
          GoRoute(path: '/products-categories', pageBuilder: (_, s) => _page(s, const ProductCategoriesScreen())),
          GoRoute(path: '/blog-post-management', pageBuilder: (_, s) => _page(s, const BlogPostsScreen())),
          GoRoute(path: '/blog-post-categories', pageBuilder: (_, s) => _page(s, const BlogCategoriesScreen())),
          GoRoute(path: '/real-estate-management', pageBuilder: (_, s) => _page(s, const RealEstateListingsScreen())),
          GoRoute(path: '/real-estate-categories', pageBuilder: (_, s) => _page(s, const RealEstateCategoriesScreen())),
          GoRoute(path: '/course-management', pageBuilder: (_, s) => _page(s, const CoursesScreen())),
          GoRoute(path: '/course-category', pageBuilder: (_, s) => _page(s, const CourseCategoriesScreen())),
          GoRoute(path: '/gallery', pageBuilder: (_, s) => _page(s, const GalleryScreen())),
          GoRoute(path: '/integrations', pageBuilder: (_, s) => _page(s, const IntegrationsScreen())),
          GoRoute(path: '/full-website-audit', pageBuilder: (_, s) => _page(s, const FullWebsiteAuditScreen())),
          GoRoute(path: '/livechat', pageBuilder: (_, s) => _page(s, const LiveChatScreen())),
          GoRoute(
            path: '/livechat/messages/:id',
            pageBuilder: (_, s) => _page(s, LiveChatMessagesScreen(id: s.pathParameters['id']!)),
          ),
          GoRoute(
            path: '/livechat/settings/:id',
            pageBuilder: (_, s) => _page(s, LiveChatSettingsScreen(id: s.pathParameters['id']!)),
          ),
          GoRoute(
            path: '/livechat/code/:id',
            pageBuilder: (_, s) => _page(s, LiveChatCodeScreen(id: s.pathParameters['id']!)),
          ),
          GoRoute(
            path: '/livechat/help-vault/:id',
            pageBuilder: (_, s) => _page(s, LiveChatHelpVaultScreen(id: s.pathParameters['id']!)),
          ),
          GoRoute(path: '/chat-widgets', pageBuilder: (_, s) => _page(s, const ChatWidgetsScreen())),
          GoRoute(path: '/mail-accounts', pageBuilder: (_, s) => _page(s, const MailAccountsScreen())),
          GoRoute(path: '/contact-lists', pageBuilder: (_, s) => _page(s, const ContactListsScreen())),
          GoRoute(path: '/email-campaigns', pageBuilder: (_, s) => _page(s, const EmailCampaignsScreen())),
          GoRoute(path: '/email-automation', pageBuilder: (_, s) => _page(s, const EmailAutomationScreen())),
          GoRoute(path: '/ada-compliance', pageBuilder: (_, s) => _page(s, const AdaComplianceScreen())),
          GoRoute(
            path: '/ada-compliance/code/:id',
            pageBuilder: (_, s) => _page(s, AdaComplianceCodeScreen(id: s.pathParameters['id']!)),
          ),
          GoRoute(
            path: '/ada-compliance/settings/:id',
            pageBuilder: (_, s) => _page(s, AdaComplianceSettingsScreen(id: s.pathParameters['id']!)),
          ),
          GoRoute(
            path: '/workspace/:id',
            pageBuilder: (_, s) =>
                _page(s, WorkspaceScreen(id: s.pathParameters['id']!, tab: s.uri.queryParameters['tab'])),
          ),
          GoRoute(
            path: '/invite/:token',
            pageBuilder: (_, s) => _page(s, InviteAcceptScreen(token: s.pathParameters['token']!)),
          ),
          GoRoute(
            path: '/website-statistics/:slug',
            pageBuilder: (_, s) {
              final q = s.uri.queryParameters;
              return _page(
                s,
                WebsiteStatisticsScreen(
                  slug: s.pathParameters['slug']!,
                  projectId: q['projectId'],
                  projectName: q['name'],
                  projectType: q['project_type'],
                ),
              );
            },
          ),
          GoRoute(
            path: '/contacts/:listId',
            pageBuilder: (_, s) => _page(s, ContactListContactsScreen(listId: s.pathParameters['listId']!)),
          ),
          GoRoute(
            path: '/create-email-campaign',
            pageBuilder: (_, s) => _page(s, CreateEmailCampaignScreen(editId: s.uri.queryParameters['edit'])),
          ),
          GoRoute(path: '/email-campaign-templates', pageBuilder: (_, s) => _page(s, const EmailCampaignTemplatesScreen())),
          GoRoute(path: '/resell', pageBuilder: (_, s) => _page(s, const ResellScreen())),
          GoRoute(
            path: '/templates',
            pageBuilder: (_, s) => _page(s, TemplatesScreen(initialType: s.uri.queryParameters['type'])),
          ),
          for (final MapEntry(key: path, value: (type, title, crumb)) in TemplateManagerScreen.routes.entries)
            GoRoute(
              path: path,
              pageBuilder: (_, s) => _page(s, TemplateManagerScreen(type: type, title: title, crumb: crumb)),
            ),
          GoRoute(path: '/tutorial-videos', pageBuilder: (_, s) => _page(s, const TutorialVideosScreen())),
          GoRoute(
            path: '/tutorial-videos/:id',
            pageBuilder: (_, s) => _page(s, TutorialVideoScreen(id: s.pathParameters['id']!)),
          ),
          for (final entry in pendingScreens.entries)
            GoRoute(
              path: entry.key,
              pageBuilder: (_, s) => _page(s, PendingScreen(path: entry.key, info: entry.value)),
            ),
        ],
      ),
    ],
    errorPageBuilder: (context, state) => _page(
      state,
      Scaffold(body: Center(child: Text('Nothing at {path}'.trf({'path': state.uri.path})))),
    ),
  );
});
