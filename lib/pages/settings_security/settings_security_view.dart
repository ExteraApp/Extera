import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'package:extera_next/config/app_config.dart';
import 'package:extera_next/config/app_settings.dart';
import 'package:extera_next/config/themes.dart';
import 'package:extera_next/generated/l10n/l10n.dart';
import 'package:extera_next/pages/settings_security/chat_privacy_list.dart';
import 'package:extera_next/utils/adaptive_bottom_sheet.dart';
import 'package:extera_next/utils/beautify_string_extension.dart';
import 'package:extera_next/utils/matrix_sdk_extensions/msc4584_soft_ignore.dart';
import 'package:extera_next/utils/platform_infos.dart';
import 'package:extera_next/widgets/layouts/max_width_body.dart';
import 'package:extera_next/widgets/list_divider.dart';
import 'package:extera_next/widgets/matrix.dart';
import 'package:extera_next/widgets/settings_switch_list_tile.dart';
import 'settings_security.dart';

class SettingsSecurityView extends StatelessWidget {
  final SettingsSecurityController controller;

  const SettingsSecurityView(this.controller, {super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final borderRadius = BorderRadius.circular(AppConfig.borderRadius);

    final client = Matrix.of(context).client;
    final publicMasterKey =
        client.userDeviceKeys[client.userID]?.masterKey?.publicKey;

    return Scaffold(
      appBar: AppBar(
        title: Text(L10n.of(context).security),
        automaticallyImplyLeading: !FluffyThemes.isColumnMode(context),
        centerTitle: FluffyThemes.isColumnMode(context),
      ),
      body: ListTileTheme(
        iconColor: theme.colorScheme.onSurface,
        child: MaxWidthBody(
          withoutVerticalPadding: true,
          child: FutureBuilder(
            future: Matrix.of(
              context,
            ).client.getCapabilities().timeout(const Duration(seconds: 10)),
            builder: (context, snapshot) {
              final capabilities = snapshot.data;
              final error = snapshot.error;
              if (error == null && capabilities == null) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(16.0),
                    child: CircularProgressIndicator.adaptive(strokeWidth: 2),
                  ),
                );
              }
              return Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  children: [
                    Material(
                      clipBehavior: Clip.hardEdge,
                      color: theme.colorScheme.surfaceContainerHigh,
                      borderRadius: borderRadius,
                      child: Column(
                        children: [
                          ListTile(
                            title: Text(
                              L10n.of(context).security,
                              style: TextStyle(
                                color: theme.colorScheme.secondary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          ListTile(
                            trailing: const Icon(Icons.chevron_right_outlined),
                            title: Text(L10n.of(context).blockedUsers),
                            subtitle: Text(
                              L10n.of(context).thereAreCountUsersBlocked(
                                Matrix.of(context).client.ignoredUsers.length,
                              ),
                            ),
                            onTap: () => context.push(
                              '/rooms/settings/security/ignorelist',
                            ),
                          ),
                          const ListDivider(),
                          SettingsSwitchListTile.adaptive(
                            title: L10n.of(context).useSoftIgnores,
                            subtitle: L10n.of(
                              context,
                            ).useSoftIgnoresDescription,
                            setting: AppSettings.useSoftIgnores,
                          ),
                          const ListDivider(),
                          ListTile(
                            trailing: const Icon(Icons.chevron_right_outlined),
                            title: Text(L10n.of(context).softIgnoredUsers),
                            subtitle: Text(
                              L10n.of(context).thereAreCountUsersSoftIgnored(
                                Matrix.of(
                                  context,
                                ).client.softIgnoredUsers.length,
                              ),
                            ),
                            onTap: () => context.push(
                              '/rooms/settings/security/softignorelist',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Material(
                      clipBehavior: Clip.hardEdge,
                      color: theme.colorScheme.surfaceContainerHigh,
                      borderRadius: borderRadius,
                      child: Column(
                        children: [
                          ListTile(
                            title: Text(
                              L10n.of(context).privacy,
                              style: TextStyle(
                                color: theme.colorScheme.secondary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          _MetricsSwitchListTile(),
                          const ListDivider(),
                          SettingsSwitchListTile.adaptive(
                            title: L10n.of(context).hideAvatarsInInvites,
                            subtitle: L10n.of(
                              context,
                            ).hideAvatarsInInvitesDescription,
                            setting: AppSettings.hideAvatarsInInvites,
                          ),
                          if (PlatformInfos.isMobile) ...[
                            const ListDivider(),
                            SettingsSwitchListTile.adaptive(
                              title: L10n.of(
                                context,
                              ).incomingCallsOnLockScreenTitle,
                              subtitle: L10n.of(
                                context,
                              ).incomingCallsOnLockScreenSubtitle,
                              setting: AppSettings.incomingCallsOnLockScreen,
                            ),
                          ],
                          const ListDivider(),
                          SettingsSwitchListTile.adaptive(
                            title: L10n.of(context).cleanExif,
                            subtitle: L10n.of(context).cleanExifDescription,
                            setting: AppSettings.cleanExif,
                          ),
                          const ListDivider(),
                          SettingsSwitchListTile.adaptive(
                            title: L10n.of(context).doNotSendIfCantClean,
                            subtitle: L10n.of(
                              context,
                            ).doNotSendIfCantCleanDescription,
                            setting: AppSettings.doNotSendIfCantClean,
                          ),
                          const ListDivider(),
                          SettingsSwitchListTile.adaptive(
                            title: L10n.of(context).sendTypingNotifications,
                            subtitle: L10n.of(
                              context,
                            ).sendTypingNotificationsDescription,
                            setting: AppSettings.sendTypingNotifications,
                          ),
                          const ListDivider(),
                          SettingsSwitchListTile.adaptive(
                            title: L10n.of(context).sendReadReceipts,
                            subtitle: L10n.of(
                              context,
                            ).sendReadReceiptsDescription,
                            setting: AppSettings.sendPublicReadReceipts,
                          ),
                          const ListDivider(),
                          SettingsSwitchListTile.adaptive(
                            title: L10n.of(context).autoMarkUnavailable,
                            subtitle: L10n.of(
                              context,
                            ).autoMarkUnavailableDescription,
                            setting: AppSettings.autoMarkUnavailable,
                          ),
                          const ListDivider(),
                          ListTile(
                            trailing: const Icon(Icons.chevron_right_outlined),
                            title: Text(L10n.of(context).activityPrivacy),
                            subtitle: Text(
                              L10n.of(context).activityPrivacyDescription,
                            ),
                            onTap: () => context.push(
                              '/rooms/settings/security/activity',
                            ),
                          ),
                          const ListDivider(),
                          ListTile(
                            trailing: const Icon(Icons.chevron_right_outlined),
                            title: Text(
                              L10n.of(context).individualChatPrivacySettings,
                            ),
                            subtitle: Text(
                              L10n.of(
                                context,
                              ).individualChatPrivacySettingsDescription,
                            ),
                            onTap: () {
                              showAdaptiveBottomSheet(
                                context: context,
                                builder: (context) {
                                  return ChatPrivacyList(
                                    client: Matrix.of(context).client,
                                  );
                                },
                              );
                            },
                          ),
                          if (Matrix.of(context).client.encryption != null &&
                              PlatformInfos.isMobile) ...[
                            const ListDivider(),
                            ListTile(
                              trailing: const Icon(
                                Icons.chevron_right_outlined,
                              ),
                              title: Text(L10n.of(context).appLock),
                              subtitle: Text(
                                L10n.of(context).appLockDescription,
                              ),
                              onTap: controller.setAppLockAction,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Material(
                      clipBehavior: Clip.hardEdge,
                      color: theme.colorScheme.surfaceContainerHigh,
                      borderRadius: borderRadius,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                          children: [
                            ListTile(
                              title: Text(
                                L10n.of(context).shareKeysWith,
                                style: TextStyle(
                                  color: theme.colorScheme.secondary,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              subtitle: Text(
                                L10n.of(context).shareKeysWithDescription,
                              ),
                            ),
                            ListTile(
                              title: Material(
                                borderRadius: BorderRadius.circular(
                                  AppConfig.borderRadius / 2,
                                ),
                                color: theme.colorScheme.surfaceContainerLow,
                                child: DropdownButton<ShareKeysWith>(
                                  isExpanded: true,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8.0,
                                  ),
                                  borderRadius: BorderRadius.circular(
                                    AppConfig.borderRadius / 2,
                                  ),
                                  underline: const SizedBox.shrink(),
                                  value: Matrix.of(
                                    context,
                                  ).client.shareKeysWith,
                                  items: ShareKeysWith.values
                                      .map(
                                        (share) => DropdownMenuItem(
                                          value: share,
                                          child: Text(
                                            share.localized(L10n.of(context)),
                                          ),
                                        ),
                                      )
                                      .toList(),
                                  onChanged: controller.changeShareKeysWith,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Material(
                      clipBehavior: Clip.hardEdge,
                      color: theme.colorScheme.surfaceContainerHigh,
                      borderRadius: borderRadius,
                      child: Column(
                        children: [
                          ListTile(
                            title: Text(
                              L10n.of(context).account,
                              style: TextStyle(
                                color: theme.colorScheme.secondary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          if (publicMasterKey != null) ...[
                            ListTile(
                              title: Text(L10n.of(context).yourPublicKey),
                              leading: const Icon(Icons.verified_user_outlined),
                              subtitle: SelectableText(
                                publicMasterKey.beautified,
                                style: TextStyle(
                                  fontFamily: AppSettings.monospaceFont.value,
                                  fontFamilyFallback: AppSettings
                                      .monospaceFallbackFonts
                                      .value
                                      .split(','),
                                ),
                              ),
                            ),
                            const ListDivider(),
                          ],
                          ListTile(
                            title: Text(L10n.of(context).deviceIdentityKey),
                            leading: const Icon(Icons.mobile_friendly_outlined),
                            subtitle: SelectableText(
                              Matrix.of(
                                context,
                              ).client.fingerprintKey.beautified,
                              style: TextStyle(
                                fontFamily: AppSettings.monospaceFont.value,
                                fontFamilyFallback: AppSettings
                                    .monospaceFallbackFonts
                                    .value
                                    .split(','),
                              ),
                            ),
                          ),
                          if (capabilities?.mChangePassword?.enabled != false ||
                              error != null) ...[
                            const ListDivider(),
                            ListTile(
                              leading: const Icon(Icons.password_outlined),
                              trailing: const Icon(
                                Icons.chevron_right_outlined,
                              ),
                              title: Text(L10n.of(context).changePassword),
                              onTap: () => context.push(
                                '/rooms/settings/security/password',
                              ),
                            ),
                          ],
                          const ListDivider(),
                          ListTile(
                            iconColor: Colors.orange,
                            leading: const Icon(Icons.delete_sweep_outlined),
                            title: Text(
                              L10n.of(context).dehydrate,
                              style: const TextStyle(color: Colors.orange),
                            ),
                            onTap: controller.dehydrateAction,
                          ),
                          const ListDivider(),
                          ListTile(
                            iconColor: Colors.red,
                            leading: const Icon(Icons.delete_outlined),
                            title: Text(
                              L10n.of(context).deleteAccount,
                              style: const TextStyle(color: Colors.red),
                            ),
                            onTap: controller.deleteAccountAction,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

extension on ShareKeysWith {
  String localized(L10n l10n) {
    switch (this) {
      case ShareKeysWith.all:
        return l10n.allDevices;
      case ShareKeysWith.crossVerifiedIfEnabled:
        return l10n.crossVerifiedDevicesIfEnabled;
      case ShareKeysWith.crossVerified:
        return l10n.crossVerifiedDevices;
      case ShareKeysWith.directlyVerifiedOnly:
        return l10n.verifiedDevicesOnly;
    }
  }
}

class _MetricsSwitchListTile extends StatefulWidget {
  const _MetricsSwitchListTile();

  @override
  State<_MetricsSwitchListTile> createState() => _MetricsSwitchListTileState();
}

class _MetricsSwitchListTileState extends State<_MetricsSwitchListTile> {
  @override
  Widget build(BuildContext context) {
    return SwitchListTile.adaptive(
      title: Text(L10n.of(context).enableMetrics),
      subtitle: Text(L10n.of(context).enableMetricsDescription),
      value: AppSettings.metricsEnabled.value == 'yes',
      onChanged: (value) async {
        await AppSettings.metricsEnabled.setItem(value ? 'yes' : 'no');
        setState(() {});
      },
    );
  }
}
