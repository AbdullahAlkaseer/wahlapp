import 'dart:js_interop';

@JS('downloadTestJson')
external void _downloadTestJson(JSString json);

void downloadTestJson(String json) {
  _downloadTestJson(json.toJS);
}