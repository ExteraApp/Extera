import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:universal_html/html.dart' as web;

import 'package:extera_next/generated/l10n/l10n.dart';
import 'package:extera_next/pages/intro/intro_page.dart';
import 'package:extera_next/utils/localized_exception_extension.dart';
import 'package:extera_next/utils/matrix_sdk_extensions/oidc_session_json_extension.dart';
import 'package:extera_next/widgets/layouts/login_scaffold.dart';
import 'package:extera_next/widgets/matrix.dart';

class IntroPagePresenter extends StatefulWidget {
  const IntroPagePresenter({super.key});

  @override
  State<IntroPagePresenter> createState() => _IntroPagePresenterState();
}

class _IntroPagePresenterState extends State<IntroPagePresenter> {
  bool isLoading = kIsWeb;
  String? loggingInToHomeserver;

  @override
  void initState() {
    super.initState();
    if (kIsWeb) _finishOidcLogin();
  }

  /// Completes the OIDC login after the auth redirect returned to the app:
  /// the web reload destroys all in-memory state, so the session snapshot
  /// stored by the oidc login flow is restored from shared preferences here.
  Future<void> _finishOidcLogin() async {
    final store = await SharedPreferences.getInstance();
    final storedHomeserverString = store.getString(
      OidcSessionJsonExtension.homeserverStoreKey,
    );
    final homeserverUrl = storedHomeserverString == null
        ? null
        : Uri.tryParse(storedHomeserverString);
    final sessionString = store.getString(OidcSessionJsonExtension.storeKey);
    final session = sessionString == null
        ? null
        : OidcSessionJsonExtension.fromJson(
            jsonDecode(sessionString) as Map<String, Object?>,
          );
    await store.remove(OidcSessionJsonExtension.storeKey);
    await store.remove(OidcSessionJsonExtension.homeserverStoreKey);
    if (!mounted) return;

    if (homeserverUrl == null || session == null) {
      setState(() => isLoading = false);
      return;
    }
    setState(() => loggingInToHomeserver = homeserverUrl.origin);
    try {
      final returnUrl = Uri.parse(web.window.location.href);
      final queryParameters = returnUrl.hasFragment
          ? Uri.parse(returnUrl.fragment).queryParameters
          : returnUrl.queryParameters;
      final code = queryParameters['code'] as String;
      final state = queryParameters['state'] as String;

      final client = await Matrix.of(context).getLoginClient();
      await client.checkHomeserver(homeserverUrl);
      await client.oidcLogin(session: session, code: code, state: state);
      if (!mounted) return;
      context.go('/backup');
    } catch (e, s) {
      Logs().w('Unable to login via OIDC', e, s);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.toLocalizedString(context))));
      }
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return LoginScaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CircularProgressIndicator.adaptive(),
              if (loggingInToHomeserver != null)
                Text(L10n.of(context).logInTo(loggingInToHomeserver!)),
            ],
          ),
        ),
      );
    }
    return const IntroPage();
  }
}
