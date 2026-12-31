import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uth_room_booking/features/booking/controllers/group_invite_cubit.dart';
import "package:flutter/material.dart";
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uth_room_booking/core/platform/app_permissions.dart';
import 'package:uth_room_booking/core/router/app_route.dart';
import 'package:uth_room_booking/core/router/app_router.dart';
import 'package:uth_room_booking/features/booking/data/asset_catalog.dart';
import 'package:uth_room_booking/shared/layouts/shell_catalog_content.dart';
import 'package:uth_room_booking/shared/widgets/app_connection_notice.dart';

import "package:uth_room_booking/theme/app_theme.dart";

import 'package:uth_room_booking/features/auth/data/remembered_session_storage.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Listen before Supabase subscribes to the same broadcast stream.
  final invites = GroupInviteCubit(AppLinks().uriLinkStream);
  const url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://oveodjqeffgrfynfudog.supabase.co',
  );
  final sessionStorage = RememberedSessionStorage(Uri.parse(url).host);
  final supabase = await Supabase.initialize(
    httpClient: _SupabaseHttpClient(),
    url: url,
    authOptions: FlutterAuthClientOptions(
      localStorage: sessionStorage,
      detectSessionInUriPredicate: (uri) {
        // Invitation codes are not OAuth authorization codes.
        if (uri.scheme == 'uthlab') return false;
        final fragment = Uri.splitQueryString(uri.fragment);
        return const [
          'access_token',
          'code',
          'error',
          'error_code',
          'error_description',
        ].any(
          (key) =>
              uri.queryParameters.containsKey(key) || fragment.containsKey(key),
        );
      },
    ),
    publishableKey: const String.fromEnvironment(
      'SUPABASE_PUBLISHABLE_KEY',
      defaultValue: 'sb_publishable_XErseFFdvy439f915bKflw_ZZKEQBFy',
    ),
  );
  runApp(
    BlocProvider(
      create: (_) => invites,
      lazy: false,
      child: MyApp(supabase: supabase.client, sessionStorage: sessionStorage),
    ),
  );
}

class _SupabaseHttpClient extends http.BaseClient {
  final _client = http.Client();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    final path = request.url.path;
    final signInRequest =
        path.endsWith('/auth/v1/token') ||
        path.endsWith('/auth/v1/logout') ||
        path.endsWith('/functions/v1/sign-in-by-code') ||
        (request.method == 'GET' && path.endsWith('/rest/v1/profiles'));

    if (!signInRequest) return _client.send(request);
    return _readResponse(request).timeout(const Duration(seconds: 10));
  }

  Future<http.StreamedResponse> _readResponse(http.BaseRequest request) async {
    final response = await _client.send(request);
    final body = await response.stream.toBytes();
    return http.StreamedResponse(
      Stream.value(body),
      response.statusCode,
      headers: response.headers,
      request: response.request,
      reasonPhrase: response.reasonPhrase,
    );
  }

  @override
  void close() {
    _client.close();
    super.close();
  }
}

class MyApp extends StatefulWidget {
  const MyApp({super.key, this.supabase, this.sessionStorage});

  final SupabaseClient? supabase;
  final RememberedSessionStorage? sessionStorage;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final _navigation = _AppNavigationObserver();
  ShellCatalogController? _catalog;

  ShellCatalogController? _catalogFor(RouteSettings settings) {
    final client = widget.supabase;
    if (client == null ||
        client.auth.currentSession == null ||
        (settings.name != AppRoute.home && settings.name != AppRoute.rooms)) {
      return null;
    }
    return _catalog ??= ShellCatalogController(
      load: () => loadAssetCatalog(client),
    );
  }

  StreamSubscription<AuthState>? _authSubscription;
  late final AppLifecycleListener _lifecycle;
  final _initialPermissions = Completer<void>();
  bool _requestedPermissions = false;

  @override
  void initState() {
    super.initState();
    // A hot restart can leave the platform keyboard open without a focused field.
    unawaited(SystemChannels.textInput.invokeMethod<void>('TextInput.hide'));
    _authSubscription = widget.supabase?.auth.onAuthStateChange.listen(
      (state) {
        if (state.event == AuthChangeEvent.signedOut && state.session == null) {
          _catalog?.close();
          _catalog = null;
          _navigation.returnToLogin();
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        // Temporary refresh failures keep the app open while the SDK retries.
      },
    );
    _lifecycle = AppLifecycleListener(onResume: _requestPermissions);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        _requestPermissions();
      }
    });
  }

  Future<void> _requestPermissions() async {
    if (!mounted || _requestedPermissions) return;
    _requestedPermissions = true;
    try {
      await AppPermissions.requestOnFirstLaunch();
    } finally {
      _initialPermissions.complete();
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    _catalog?.close();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: AppTheme.light,
      debugShowCheckedModeBanner: false,
      builder: (_, child) => AppConnectionNotice(child: child!),
      navigatorObservers: [_navigation],
      onGenerateRoute: (settings) => AppRouter.onGenerateRoute(
        settings,
        catalogController: _catalogFor(settings),
        initialPermissions: _initialPermissions.future,
        supabase: widget.supabase,
        sessionStorage: widget.sessionStorage,
      ),
    );
  }
}

class _AppNavigationObserver extends NavigatorObserver {
  bool _hasSignedInRoute = false;

  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    switch (topRoute.settings.name) {
      case AppRoute.home:
        _hasSignedInRoute = true;
      case AppRoute.login:
      case AppRoute.splash:
        _hasSignedInRoute = false;
    }
  }

  void returnToLogin() {
    if (!_hasSignedInRoute) return;
    _hasSignedInRoute = false;
    FocusManager.instance.primaryFocus?.unfocus();
    navigator?.pushNamedAndRemoveUntil<void>(AppRoute.login, (_) => false);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    FocusManager.instance.primaryFocus?.unfocus();
  }
}
