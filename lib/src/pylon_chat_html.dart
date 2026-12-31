import 'dart:convert';

import 'package:pylon_chat/src/pylon_config.dart';

/// JSON for inlining in a `<script>`, with `<` escaped so a value cannot
/// close the tag.
String _js(Object value) => jsonEncode(value).replaceAll('<', r'\u003c');

/// HTML that loads the widget and opens its popup.
///
/// Keeps the body hidden until Pylon has fetched its data and the popup's
/// layout stops changing, then fades it in. Posts `loaded` once the widget
/// script loads, `show` and `hide`, `ready` once the body shows, `offline`
/// when the device has no connection before the popup shows, `error` when
/// the widget script fails, and `dismiss` on a tap outside before the popup
/// shows. Once it shows, a tap outside hides the popup, or only closes the
/// keyboard while a field has focus. Scrolls the focused field back into view
/// when the keyboard resizes the WebView.
///
/// Without [open], boots Pylon without opening the popup, for
/// `PylonChatView.preload`, which opens it later with `openChat()`.
String pylonChatHtml(
  PylonConfig config,
  PylonUser user,
  Map<String, Object?>? ticketFormFields, {
  bool open = true,
}) =>
    '''
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no">
<style>
html, body { margin: 0; width: 100%; height: 100%; background: transparent; }
body { opacity: 0; transform: translateY(12px); pointer-events: none;
  transition: opacity 200ms ease-out, transform 200ms ease-out; }
html.pylon-ready body { opacity: 1; transform: none; pointer-events: auto; }
</style>
</head>
<body>
<script>
// Sends an event to Flutter.
function post(type, value) {
  if (window.flutter_inappwebview) window.flutter_inappwebview.callHandler('pylon', type, value);
}
// Calls [callback] with whether the device is online. WKWebView can report
// offline while connected, so an offline navigator.onLine is checked with a
// request.
function checkOnline(callback) {
  if (navigator.onLine !== false) return callback(true);
  fetch(${_js(config.scriptUrl)}, { method: 'HEAD', mode: 'no-cors', cache: 'no-store' })
    .then(function() { callback(true); }, function() { callback(false); });
}
window.pylon = { chat_settings: ${_js(pylonChatSettings(config, user))} };
// Pylon's install snippet: queues Pylon(...) calls until the script loads.
(function() {
  var stub = function() { stub.e(arguments); };
  stub.q = [];
  stub.e = function(args) { stub.q.push(args); };
  window.Pylon = stub;
  function load() {
    var script = document.createElement('script');
    script.async = true;
    script.src = ${_js(config.scriptUrl)};
    script.onload = function() { post('loaded'); };
    script.onerror = function() {
      checkOnline(function(online) { post(online ? 'error' : 'offline'); });
    };
    document.head.appendChild(script);
  }
  if (document.readyState === 'complete') load();
  else window.addEventListener('load', load, false);
})();
var ready = false;
// Fades the chat in and tells Flutter it is ready.
function reveal() {
  if (ready) return;
  ready = true;
  document.documentElement.classList.add('pylon-ready');
  post('ready');
}
// Position and size of every element, as one string to compare.
function layout() {
  var rects = [];
  var elements = document.body.querySelectorAll('*');
  for (var i = 0; i < elements.length; i++) {
    if (elements[i].tagName === 'SCRIPT') continue;
    var r = elements[i].getBoundingClientRect();
    rects.push(Math.round(r.left), Math.round(r.top), Math.round(r.width), Math.round(r.height));
  }
  return rects.join();
}
// Whether Pylon has made a data request yet, on the page or in its iframes.
function fetched() {
  var frames = [window];
  var iframes = document.querySelectorAll('iframe');
  for (var i = 0; i < iframes.length; i++) frames.push(iframes[i].contentWindow);
  for (var j = 0; j < frames.length; j++) {
    try {
      var entries = frames[j].performance.getEntriesByType('resource');
      for (var k = 0; k < entries.length; k++) {
        var type = entries[k].initiatorType;
        if (type === 'fetch' || type === 'xmlhttprequest') return true;
      }
    } catch (e) {}
  }
  return false;
}
// Reveals once data has loaded and the layout holds still for 300ms, or
// after 3s at most.
function revealWhenSettled() {
  var start = Date.now();
  var last = null;
  var stableSince = start;
  (function check() {
    if (ready) return;
    var now = Date.now();
    var current = layout();
    if (current !== last || !fetched()) {
      last = current;
      stableSince = now;
    }
    if (now - stableSince >= 300 || now - start >= 3000) reveal();
    else requestAnimationFrame(check);
  })();
}
Pylon('onShow', function() {
  post('show');
  revealWhenSettled();
});
Pylon('onHide', function() { post('hide'); });
var ticketFormFields = {};
// Pylon replaces all values on each call, so this adds to the earlier ones.
function setTicketFormFields(fields) {
  ticketFormFields = Object.assign({}, ticketFormFields, fields);
  Pylon('setTicketFormFields', ticketFormFields);
}
setTicketFormFields(${_js(ticketFormFields ?? {})});
// Opens the chat, or reports `offline` at once without a connection.
function openChat() {
  checkOnline(function(online) {
    if (online) Pylon('show');
    else post('offline');
  });
}
window.addEventListener('offline', function() { if (!ready) post('offline'); });
${open ? 'openChat();' : ''}
// The text field with focus, looking inside Pylon's iframes.
function focusedField() {
  var element = document.activeElement;
  while (element && element.tagName === 'IFRAME') {
    try { element = element.contentDocument.activeElement; } catch (e) { return null; }
  }
  if (!element) return null;
  if (element.isContentEditable || /^(INPUT|TEXTAREA|SELECT)\$/.test(element.tagName)) return element;
  return null;
}
// The keyboard resizes the page. Keep the focused field in view.
var scrollTimer = null;
window.addEventListener('resize', function() {
  clearTimeout(scrollTimer);
  scrollTimer = setTimeout(function() {
    var field = focusedField();
    if (field) field.scrollIntoView({ block: 'center' });
  }, 100);
});
// Whether the tap landed outside the chat popup.
function outside(event) {
  return event.target === document.documentElement || event.target === document.body;
}
// A tap outside closes the keyboard if a field had focus, else the chat.
// The field is read on pointerdown, before the tap takes its focus away.
var editing = null;
document.addEventListener('pointerdown', function(event) {
  editing = outside(event) ? focusedField() : null;
}, true);
document.addEventListener('click', function(event) {
  if (!outside(event)) return;
  if (editing) editing.blur();
  else if (ready) Pylon('hide');
  else post('dismiss');
  editing = null;
});
</script>
</body>
</html>
''';
