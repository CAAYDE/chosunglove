import 'dart:convert';
import 'dart:io';

import 'package:chosung_game/core/report/word_report_gate.dart';
import 'package:flutter_test/flutter_test.dart';

/// 실제로 이 PC의 서버에 보내 본다. 위젯 테스트와 같은 파일에 두면 Flutter가 네트워크를 막아 400만 돌아온다.
void main() {
  const report = WordReport(id: '홍게_abcd1234', word: '홍게', chosung: 'ㅎㄱ', appVersion: '1.2.1+11');

  Future<(WordReportResult, String, Map<String, dynamic>)> sendTo(int status) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    late String path;
    late Map<String, dynamic> body;
    server.listen((req) async {
      path = req.uri.path;
      body = jsonDecode(await utf8.decodeStream(req)) as Map<String, dynamic>;
      req.response.statusCode = status;
      if (status == 302) req.response.headers.set('location', 'http://127.0.0.1:${server.port}/login');
      req.response.write('{}');
      await req.response.close();
    });
    final result = await FirestoreWordReportGate(
      projectId: 'demo',
      baseUrl: 'http://127.0.0.1:${server.port}',
    ).send(report);
    await server.close(force: true);
    return (result, path, body);
  }

  test('보안 규칙이 받는 형식으로 보낸다', () async {
    final (result, path, body) = await sendTo(200);
    expect(result, WordReportResult.sent);
    expect(path, '/v1/projects/demo/databases/(default)/documents:commit');
    final write = (body['writes'] as List).single as Map<String, dynamic>;
    final update = write['update'] as Map<String, dynamic>;
    expect(update['name'], 'projects/demo/databases/(default)/documents/word_reports/홍게_abcd1234');
    expect(update['fields'], {
      'word': {'stringValue': '홍게'},
      'chosung': {'stringValue': 'ㅎㄱ'},
      'app': {'stringValue': '1.2.1+11'},
    });
    expect(write['updateTransforms'], [
      {'fieldPath': 'at', 'setToServerValue': 'REQUEST_TIME'},
    ]);
    expect(write['currentDocument'], {'exists': false});
  });

  test('응답에 따라 끝내거나 다시 보낸다', () async {
    for (final (status, expected) in [
      (409, WordReportResult.sent),
      (400, WordReportResult.refused),
      (403, WordReportResult.refused),
      (429, WordReportResult.retryLater),
      (503, WordReportResult.retryLater),
      (302, WordReportResult.retryLater),
    ]) {
      expect((await sendTo(status)).$1, expected, reason: '$status');
    }
  });

  test('연결되지 않거나 답이 없으면 나중에 다시 보낸다', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final url = 'http://127.0.0.1:${server.port}';
    server.listen((_) {}); // 답하지 않는다
    final silent = FirestoreWordReportGate(projectId: 'demo', baseUrl: url, timeout: const Duration(milliseconds: 200));
    expect(await silent.send(report), WordReportResult.retryLater);
    await server.close(force: true);
    expect(await silent.send(report), WordReportResult.retryLater);
  });
}
