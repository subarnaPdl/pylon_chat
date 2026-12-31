import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:pylon_chat/src/pylon_chat_html.dart';
import 'package:pylon_chat/src/pylon_chat_route.dart';
import 'package:pylon_chat/src/pylon_chat_spinner.dart';
import 'package:pylon_chat/src/pylon_config.dart';
import 'package:url_launcher/url_launcher.dart';

/// Sends commands to a [PylonChatView].
///
/// Commands sent while the chat loads run once it shows.
class PylonChatController {
  final _pending = <String>[];
  InAppWebViewController? _webView;

  /// Opens the chat window.
  void show() => _call('show');

  /// Closes the chat window.
  void hide() => _call('hide');

  /// Opens a new conversation with [message] typed in the composer.
  void showNewMessage(String message, {bool isHtml = false}) =>
      _call('showNewMessage', [
        message,
        if (isHtml) {'isHtml': true},
      ]);

  /// Opens ticket form [slug], with [fields] prefilled by field slug.
  void showTicketForm(String slug, {Map<String, Object?>? fields}) {
    if (fields != null) setTicketFormFields(fields);
    _call('showTicketForm', [slug]);
  }

  /// Prefills ticket forms with [fields], by field slug. Keeps the other
  /// values already set, such as [PylonChatView.ticketFormFields].
  void setTicketFormFields(Map<String, Object?> fields) =>
      _run('setTicketFormFields(${jsonEncode(fields)});');

  /// Sets custom fields on the next conversation the person starts.
  void setNewIssueCustomFields(Map<String, Object?> fields) =>
      _call('setNewIssueCustomFields', [fields]);

  /// Opens knowledge base article [articleId].
  void showKnowledgeBaseArticle(String articleId) =>
      _call('showKnowledgeBaseArticle', [articleId]);

  void _call(String command, [List<Object?> args = const []]) =>
      _run('window.Pylon.apply(null, ${jsonEncode([command, ...args])});');

  void _run(String script) {
    final webView = _webView;
    if (webView == null) {
      _pending.add(script);
    } else {
      webView.evaluateJavascript(source: script).ignore();
    }
  }

  void _attach(InAppWebViewController webView) {
    _webView = webView;
    for (final script in _pending) {
      webView.evaluateJavascript(source: script).ignore();
    }
    _pending.clear();
  }
}

/// The Pylon chat, opened as soon as it loads.
///
/// Put it on a [PylonChatRoute] or [PylonChatPage]. No Scaffold needed. It
/// stays above the keyboard and inside the safe area.
///
/// A tap outside the chat closes the keyboard, or the chat if no keyboard is
/// open. Closing the chat pops the route, unless [onHide] is given. A new
/// [config], [user] or [ticketFormFields] reloads the chat.
class PylonChatView extends StatefulWidget {
  /// Creates a [PylonChatView].
  const PylonChatView({
    required this.config,
    required this.user,
    this.ticketFormFields,
    this.controller,
    this.onHide,
    this.onError,
    this.onStatusChanged,
    this.onOpenUrl,
    this.loadingBuilder,
    this.loadTimeout = const Duration(seconds: 10),
    super.key,
  });

  /// Workspace settings.
  final PylonConfig config;

  /// The signed-in person. Pylon does not load without one.
  final PylonUser user;

  /// Values to prefill on ticket forms, by field slug.
  final Map<String, Object?>? ticketFormFields;

  /// Sends commands to the chat.
  final PylonChatController? controller;

  /// Runs when the chat closes. Default: pops the route.
  final VoidCallback? onHide;

  /// Runs once, instead of [onHide], when the chat fails to load or the
  /// WebView crashes, with the reason. Default: [onHide].
  final ValueChanged<PylonChatError>? onError;

  /// Runs when the status changes. A reload goes back to loading.
  final ValueChanged<PylonChatStatus>? onStatusChanged;

  /// Opens a web, mail or phone link tapped in the chat. Default: launches
  /// it in the external app.
  final Future<void> Function(Uri url)? onOpenUrl;

  /// Shown while loading and after a failed load. Default: a spinner.
  final WidgetBuilder? loadingBuilder;

  /// How long the chat may take to load before [onError] runs.
  final Duration loadTimeout;

  /// Boots Pylon in a hidden WebView without opening it. The next
  /// [PylonChatView] with the same [config], [user] and [ticketFormFields]
  /// shows that WebView instead of loading its own, so the chat opens almost
  /// at once.
  ///
  /// Call it early, such as when the screen with the support button opens,
  /// and again after the chat closes to keep the next open fast. Does nothing
  /// if the same page is already preloaded.
  static Future<void> preload({
    required PylonConfig config,
    required PylonUser user,
    Map<String, Object?>? ticketFormFields,
  }) => _Preload.start(
    config: config,
    user: user,
    ticketFormFields: ticketFormFields,
  );

  @override
  State<PylonChatView> createState() => _PylonChatViewState();
}

/// Load status of a [PylonChatView].
enum PylonChatStatus {
  /// Loading. The chat is not showing yet.
  loading,

  /// The chat is showing.
  ready,

  /// The chat failed to load or the WebView crashed.
  failed,
}

/// Why a [PylonChatView] failed.
enum PylonChatError {
  /// The device had no connection.
  offline,

  /// The widget script failed to load while online.
  scriptFailed,

  /// The chat did not show within [PylonChatView.loadTimeout].
  timeout,

  /// The WebView's process was killed.
  crashed,
}

class _PylonChatViewState extends State<PylonChatView> {
  static const _externalSchemes = {'http', 'https', 'mailto', 'tel'};

  /// WebView settings for the chat and its preload, which must match.
  static InAppWebViewSettings _settings() => InAppWebViewSettings(
    transparentBackground: true,
    supportZoom: false,
    disableInputAccessoryView: true,
    useShouldOverrideUrlLoading: true,
    // Links for a new window load here, where shouldOverrideUrlLoading opens
    // them.
    javaScriptCanOpenWindowsAutomatically: true,
  );

  /// The HTML [view] loads.
  static String _htmlFor(PylonChatView view) =>
      pylonChatHtml(view.config, view.user, view.ticketFormFields);

  WebUri get _baseUri => WebUri(widget.config.widgetBaseUrl);

  /// Bumped to replace the WebView with a fresh one.
  var _generation = 0;

  /// The HTML the current WebView loaded.
  late var _html = _htmlFor(widget);

  /// The page [PylonChatView.preload] loaded, shown in place of a fresh
  /// load. Cleared on reload.
  late HeadlessInAppWebView? _preloaded = _Preload.take(widget);

  /// The current WebView.
  InAppWebViewController? _webView;

  /// The current WebView once the popup shows, for attaching a new
  /// controller.
  InAppWebViewController? _readyWebView;
  PylonChatStatus _status = PylonChatStatus.loading;

  /// Pylon reports a hide while it starts up, before the first show.
  var _shown = false;
  var _closed = false;
  Timer? _timeout;

  @override
  void initState() {
    super.initState();
    _startTimeout();
  }

  @override
  void didUpdateWidget(PylonChatView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?._webView = null;
      final webView = _readyWebView;
      if (webView != null) widget.controller?._attach(webView);
    }
    final html = _htmlFor(widget);
    if (html != _html) {
      _html = html;
      _reload(inBuild: true);
    }
  }

  @override
  void dispose() {
    _timeout?.cancel();
    widget.controller?._webView = null;
    super.dispose();
  }

  void _startTimeout() {
    _timeout?.cancel();
    _timeout = Timer(widget.loadTimeout, () {
      if (_status == PylonChatStatus.loading) _fail(PylonChatError.timeout);
    });
  }

  /// Replaces the WebView with a fresh one. [inBuild] is for calls from
  /// [didUpdateWidget], where the rebuild is already coming.
  void _reload({bool inBuild = false}) {
    widget.controller?._webView = null;
    _readyWebView = null;
    _preloaded = null;
    _generation++;
    _shown = false;
    _closed = false;
    _setStatus(PylonChatStatus.loading, inBuild: inBuild);
    if (!inBuild) setState(() {});
    _startTimeout();
  }

  void _fail(PylonChatError error) {
    _timeout?.cancel();
    if (!mounted || _closed) return;
    _closed = true;
    setState(() => _setStatus(PylonChatStatus.failed));
    if (widget.onError case final onError?) {
      onError(error);
    } else {
      (widget.onHide ?? _popRoute)();
    }
  }

  void _setStatus(PylonChatStatus status, {bool inBuild = false}) {
    if (_status == status) return;
    _status = status;
    final notify = widget.onStatusChanged;
    if (notify == null) return;
    if (inBuild) {
      WidgetsBinding.instance.addPostFrameCallback((_) => notify(status));
    } else {
      notify(status);
    }
  }

  void _close() {
    if (_closed) return;
    _closed = true;
    (widget.onHide ?? _popRoute)();
  }

  /// Pops the route holding the view, when it is the top route.
  void _popRoute() {
    if (ModalRoute.of(context)?.isCurrent ?? false) Navigator.of(context).pop();
  }

  void _onEvent(List<dynamic> args) {
    if (!mounted) return;
    switch (args) {
      case ['show', ...]:
        _shown = true;
        if (_status != PylonChatStatus.failed) _closed = false;
      case ['ready', ...]:
        _timeout?.cancel();
        // Pylon ignores commands until its chat window has loaded its data.
        final webView = _webView;
        if (webView != null) {
          _readyWebView = webView;
          widget.controller?._attach(webView);
        }
        setState(() => _setStatus(PylonChatStatus.ready));
      case ['hide', ...] when _shown:
        _close();
      case ['dismiss', ...]:
        _close();
      case ['offline', ...]:
        _fail(PylonChatError.offline);
      case ['error', ...]:
        _fail(PylonChatError.scriptFailed);
    }
  }

  Future<NavigationActionPolicy> _onNavigation(NavigationAction action) async {
    final url = action.request.url;
    if (url == null ||
        !action.isForMainFrame ||
        url.host == _baseUri.host ||
        url.scheme == 'about') {
      return NavigationActionPolicy.ALLOW;
    }
    await _openExternally(url);
    return NavigationActionPolicy.CANCEL;
  }

  /// Opens [url] outside the app when its scheme is web, mail or phone, and
  /// drops it otherwise.
  Future<void> _openExternally(Uri url) async {
    if (!_externalSchemes.contains(url.scheme)) return;
    if (widget.onOpenUrl case final onOpenUrl?) return onOpenUrl(url);
    await launchUrl(url, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: SafeArea(
            child: InAppWebView(
              key: ValueKey(_generation),
              headlessWebView: _preloaded,
              initialData: InAppWebViewInitialData(
                data: _html,
                baseUrl: _baseUri,
              ),
              initialSettings: _settings(),
              onWebViewCreated: (webView) {
                _webView = webView;
                webView.addJavaScriptHandler(
                  handlerName: 'pylon',
                  callback: _onEvent,
                );
                // A preloaded page booted Pylon without opening it.
                if (_preloaded != null) {
                  webView.evaluateJavascript(source: 'openChat();').ignore();
                }
              },
              shouldOverrideUrlLoading: (_, action) => _onNavigation(action),
              onWebContentProcessDidTerminate: (_) =>
                  _fail(PylonChatError.crashed),
              onRenderProcessGone: (_, _) => _fail(PylonChatError.crashed),
            ),
          ),
        ),
        if (_status != PylonChatStatus.ready)
          DefaultTextStyle(
            style: const TextStyle(color: Color(0xFFFFFFFF), fontSize: 14),
            child: (widget.loadingBuilder ?? _defaultLoading)(context),
          ),
      ],
    );
  }

  Widget _defaultLoading(BuildContext context) =>
      const Center(child: PylonChatSpinner());
}

/// Pylon booted in a hidden WebView by [PylonChatView.preload].
class _Preload {
  _Preload(this.html);

  /// The latest preload, until a [PylonChatView] takes it.
  static _Preload? _latest;

  final String html;
  late final HeadlessInAppWebView webView;

  /// Completes once [webView] has started.
  late final Future<void> _started;

  /// Whether the Pylon script has loaded, so Pylon accepts commands.
  var loaded = false;

  /// Marks the preload loaded, or drops it when the script failed.
  void _onEvent(List<dynamic> args) {
    switch (args) {
      case ['loaded', ...]:
        loaded = true;
      case ['offline' || 'error', ...]:
        _drop();
    }
  }

  /// Disposes the preload, unless a [PylonChatView] took it.
  void _drop() {
    if (_latest != this) return;
    _latest = null;
    _dispose();
  }

  /// Disposes [webView] once it has started, as it ignores earlier calls.
  void _dispose() => _started.whenComplete(webView.dispose).ignore();

  /// Replaces the latest preload with one for this page, unless it is the
  /// same page.
  static Future<void> start({
    required PylonConfig config,
    required PylonUser user,
    Map<String, Object?>? ticketFormFields,
  }) async {
    final html = pylonChatHtml(config, user, ticketFormFields, open: false);
    if (_latest?.html == html) return;
    _latest?._dispose();
    final preload = _latest = _Preload(html);
    preload.webView = HeadlessInAppWebView(
      initialData: InAppWebViewInitialData(
        data: html,
        baseUrl: WebUri(config.widgetBaseUrl),
      ),
      initialSettings: _PylonChatViewState._settings(),
      // iOS cancels navigations the settings route here without one.
      shouldOverrideUrlLoading: (_, _) async => NavigationActionPolicy.ALLOW,
      onWebViewCreated: (webView) => webView.addJavaScriptHandler(
        handlerName: 'pylon',
        callback: preload._onEvent,
      ),
      onWebContentProcessDidTerminate: (_) => preload._drop(),
      // Without this, Android kills the app along with the WebView.
      onRenderProcessGone: (_, _) => preload._drop(),
    );
    await (preload._started = preload.webView.run());
  }

  /// Takes the preloaded WebView if it has loaded the page [view] needs.
  static HeadlessInAppWebView? take(PylonChatView view) {
    final preload = _latest;
    final html = pylonChatHtml(
      view.config,
      view.user,
      view.ticketFormFields,
      open: false,
    );
    if (preload == null || !preload.loaded || preload.html != html) {
      return null;
    }
    _latest = null;
    return preload.webView;
  }
}
