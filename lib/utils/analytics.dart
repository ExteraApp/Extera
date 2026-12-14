import 'dart:io';

import 'package:extera_next/config/app_config.dart';
import 'package:extera_next/config/app_settings.dart';
import 'package:extera_next/generated/l10n/l10n.dart';
import 'package:extera_next/utils/custom_http_client.dart';
import 'package:extera_next/utils/platform_infos.dart';
import 'package:extera_next/widgets/adaptive_dialogs/show_ok_cancel_alert_dialog.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

Future<void> checkAnalytics(BuildContext context) async {
  var metricsEnabled = AppSettings.metricsEnabled.value;

  if (metricsEnabled == 'ask') {
    final result = await showOkCancelAlertDialog(
      context: context,
      title: L10n.of(context).analyticsOptInTitle,
      message: L10n.of(context).analyticsOptInMessage,
      okLabel: L10n.of(context).ok,
      cancelLabel: L10n.of(context).cancel,
      useRootNavigator: false,
    );
    if (!context.mounted) return;
    metricsEnabled = result == OkCancelResult.ok ? 'yes' : 'no';
    await AppSettings.metricsEnabled.setItem(metricsEnabled);
  }

  if (metricsEnabled != 'yes') return;

  final today = DateTime.now().toIso8601String().split('T').first;
  if (AppSettings.lastDateMetricSent.value == today) return;

  await sendAnalyticsPing(context);
  await AppSettings.lastDateMetricSent.setItem(today);
}

Future<void> sendAnalyticsPing(BuildContext context) async {
  final l10n = L10n.of(context);

  final version = await PlatformInfos.getVersion();
  final platform = kIsWeb ? 'web' : Platform.operatingSystem;
  final type = kDebugMode ? 'debug' : 'release';

  final url = Uri.parse(
    '${AppConfig.metricsUrl}?locale=${l10n.localeName}&version=$version&platform=$platform&type=$type',
  );

  final http = CustomHttpClient.createHTTPClient();
  final response = await http.post(url);

  if (response.statusCode == 200) {
    Logs().i('Metric ping sent successfully, thank you!');
  } else {
    Logs().e('Could not send metric ping');
  }
}
