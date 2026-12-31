# pylon_chat

Shows the [Pylon](https://usepylon.com) support chat in your Flutter app. Android and iOS.

It loads Pylon's web chat in a WebView, on top of the current screen. Unofficial, not made by Pylon.

## Setup

```sh
flutter pub add pylon_chat
```

Needs Flutter 3.32 or later.

- **Android:** add `<uses-permission android:name="android.permission.INTERNET" />` to `AndroidManifest.xml`.
- **iOS:** add `NSCameraUsageDescription` to `Info.plist`, for photo attachments.

## Open the chat

```dart
const chat = PylonChatView(
  config: PylonConfig(appId: '<APP_ID>'),
  user: PylonUser(
    email: 'jo@example.com',
    name: 'Jo',
    emailHash: '<HMAC of email, from your backend>',
  ),
);

// Navigator
Navigator.of(context).push(PylonChatRoute<void>(builder: (_) => chat));

// go_router
GoRoute(
  path: '/support',
  pageBuilder: (_, state) => PylonChatPage<void>(key: state.pageKey, child: chat),
)
```

The chat closes its route when the person closes it. No `Scaffold` needed.

## Open faster

Call this early, such as when the screen with the support button opens:

```dart
PylonChatView.preload(config: config, user: user).ignore();
```

It boots Pylon in a hidden WebView. The next `PylonChatView` with the same `config`, `user` and `ticketFormFields` shows that WebView instead of loading its own, so the chat opens almost at once. Each preload serves one open: call it again after the chat closes. A preload whose widget script fails to load (such as offline) is dropped, and the next view loads its own.

## Options

| `PylonChatView` | |
|---|---|
| `config` | `appId`, `widgetBaseUrl` (EU: `https://widget.eu.usepylon.com`), `primaryColor`. |
| `user` | `email` and `name` are required. Also `emailHash`, `avatarUrl`, `accountId`, `accountExternalId`. |
| `ticketFormFields` | Values to prefill on ticket forms, by field slug. Slugs come from your Pylon ticket form settings. |
| `controller` | Sends commands, see below. |
| `onHide` | Runs when the chat closes. Default: closes the route. |
| `onOpenUrl` | Opens a web, mail or phone link tapped in the chat. Default: launches it in the external app. |
| `onError` | Runs instead of `onHide` with a `PylonChatError`: `offline` at once when the device has no connection, `scriptFailed` when the widget script fails to load while online, `timeout` when the chat does not show within `loadTimeout` (10s), `crashed` when the WebView process is killed. |
| `onStatusChanged` | `loading`, `ready` or `failed`. |
| `loadingBuilder` | Shown while loading. Default: a spinner. |

Changing `config`, `user` or `ticketFormFields` reloads the chat. Links open outside the app.

## Controller

```dart
final controller = PylonChatController();

controller.show();
controller.hide();
controller.showNewMessage('I need help with my invoice');
controller.showTicketForm('support-ticket', fields: {'subject': 'Refund'});
controller.setTicketFormFields({'company_name': 'Acme'});
controller.setNewIssueCustomFields({'plan': 'pro'});
controller.showKnowledgeBaseArticle('<ARTICLE_ID>');
```

Commands sent while the chat loads run once it shows.

## Limitations

- Needs a connection, and loads again on every open.
- System back closes the chat.
- No push notifications.
