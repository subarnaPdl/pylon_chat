/// Workspace settings for the Pylon chat widget.
class PylonConfig {
  /// Creates a [PylonConfig].
  const PylonConfig({
    required this.appId,
    this.widgetBaseUrl = 'https://widget.usepylon.com',
    this.primaryColor,
  });

  /// The Pylon chat app ID (Pylon settings, Chat Widget).
  final String appId;

  /// Widget host. `https://widget.eu.usepylon.com` for EU workspaces.
  final String widgetBaseUrl;

  /// Hex accent color for the widget, such as `#3B82F6`.
  final String? primaryColor;

  /// URL of the widget script for [appId].
  String get scriptUrl => '$widgetBaseUrl/widget/${Uri.encodeComponent(appId)}';
}

/// The signed-in person the chat is opened for.
class PylonUser {
  /// Creates a [PylonUser].
  const PylonUser({
    required this.email,
    required this.name,
    this.emailHash,
    this.avatarUrl,
    this.accountId,
    this.accountExternalId,
  });

  /// Email that identifies the person in Pylon.
  final String email;

  /// Display name.
  final String name;

  /// HMAC-SHA256 of [email] with your Pylon identity secret. Make it on your
  /// backend. Needed when identity verification is on.
  final String? emailHash;

  /// Profile image URL.
  final String? avatarUrl;

  /// Pylon account ID to file conversations under.
  final String? accountId;

  /// Your own ID for the account to file conversations under.
  final String? accountExternalId;
}

/// The `window.pylon.chat_settings` object for [config] and [user].
Map<String, Object> pylonChatSettings(PylonConfig config, PylonUser user) => {
  'app_id': config.appId,
  'primary_color': ?config.primaryColor,
  'email': user.email,
  'name': user.name,
  'email_hash': ?user.emailHash,
  'avatar_url': ?user.avatarUrl,
  'account_id': ?user.accountId,
  'account_external_id': ?user.accountExternalId,
};
