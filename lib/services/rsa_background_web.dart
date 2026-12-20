import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

Future<Map<String, String>?> prepareRsaKey() async {
  web.Worker? worker;
  try {
    final url = Uri.parse(web.document.baseURI).resolve('rsa-worker.js');
    final isolate = worker = web.Worker(url.toString().toJS);
    final result = Completer<Map<String, String>?>();
    isolate.onmessage = ((web.MessageEvent event) {
      if (result.isCompleted) return;
      try {
        final data = jsonDecode((event.data as JSString).toDart);
        result.complete((data as Map).cast<String, String>());
      } catch (_) {
        result.complete(null);
      }
    }).toJS;
    isolate.onerror = ((web.Event event) {
      event.preventDefault();
      if (!result.isCompleted) result.complete(null);
    }).toJS;
    return await result.future.timeout(
      const Duration(seconds: 30),
      onTimeout: () => null,
    );
  } catch (_) {
    return null;
  } finally {
    worker?.terminate();
  }
}
