import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// 단어 제보 설정. 값은 빌드할 때 `--dart-define-from-file=env/release.json`으로 넣는다.
/// 안 넣으면 제보 버튼이 나오지 않고, 게임과 메일 문의는 그대로 동작한다.
abstract final class WordReportConfig {
  /// Firebase 콘솔 > 프로젝트 설정의 "프로젝트 ID"
  static const projectId = String.fromEnvironment('WORD_REPORT_PROJECT_ID');

  /// 개발 중에 가짜 서버로 확인할 때만 바꾼다.
  static const baseUrl = String.fromEnvironment(
    'WORD_REPORT_BASE_URL',
    defaultValue: 'https://firestore.googleapis.com',
  );
}

/// 제보 하나. 누가 보냈는지 알 수 있는 값은 넣지 않는다 (개인정보처리방침과 같아야 한다).
class WordReport {
  const WordReport({required this.id, required this.word, required this.chosung, required this.appVersion});

  /// 문서 이름. 단어로 시작해서 Firebase 콘솔 목록에서 단어가 바로 보이고, 같은 단어끼리 모인다.
  /// 다시 보내도 같은 이름이라 두 번 쌓이지 않는다.
  final String id;
  final String word;
  final String chosung;
  final String appVersion;
}

enum WordReportResult {
  /// 저장됨
  sent,

  /// 연결 문제. 나중에 다시 보내면 된다
  retryLater,

  /// 서버가 거절함. 규칙에 안 맞거나, 이미 저장됐는데 답을 못 받아 또 보낸 경우
  refused,
}

abstract class WordReportGate {
  bool get enabled;

  Future<WordReportResult> send(WordReport report);
}

class NoWordReportGate implements WordReportGate {
  const NoWordReportGate();

  @override
  bool get enabled => false;

  @override
  Future<WordReportResult> send(WordReport report) async => WordReportResult.retryLater;
}

/// Firestore에 REST로 바로 저장한다. Firebase 패키지를 넣지 않아 앱 용량이 늘지 않는다.
///
/// 앱은 추가만 할 수 있다. 무엇을 받아 줄지는 firebase/firestore.rules가 정한다.
class FirestoreWordReportGate implements WordReportGate {
  FirestoreWordReportGate({
    required this.projectId,
    this.baseUrl = 'https://firestore.googleapis.com',
    this.timeout = const Duration(seconds: 10),
  });

  final String projectId;
  final String baseUrl;
  final Duration timeout;

  static const collection = 'word_reports';

  String get _documents => 'projects/$projectId/databases/(default)/documents';

  @override
  bool get enabled => projectId.isNotEmpty;

  @override
  Future<WordReportResult> send(WordReport report) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final status = await _post(client, report).timeout(timeout);
      return switch (status) {
        200 || 409 => WordReportResult.sent, // 409: 같은 이름의 문서가 이미 있다
        408 || 429 || >= 500 => WordReportResult.retryLater,
        _ => WordReportResult.refused,
      };
    } on Exception {
      return WordReportResult.retryLater;
    } finally {
      client.close(force: true);
    }
  }

  Future<int> _post(HttpClient client, WordReport report) async {
    final request = await client.postUrl(Uri.parse('$baseUrl/v1/$_documents:commit'));
    // 무료 Wi-Fi 로그인 화면 같은 곳으로 넘어가 200을 받는 일을 막는다
    request.followRedirects = false;
    request.headers.contentType = ContentType('application', 'json', charset: 'utf-8');
    request.add(utf8.encode(jsonEncode(body(report))));
    final response = await request.close();
    await response.drain<void>();
    // 다른 곳으로 돌리는 응답(3xx)은 우리 서버의 답이 아니다
    return response.statusCode >= 300 && response.statusCode < 400 ? 503 : response.statusCode;
  }

  /// 테스트에서도 쓰기 위해 공개.
  Map<String, Object?> body(WordReport report) => {
    'writes': [
      {
        'update': {
          'name': '$_documents/$collection/${report.id}',
          'fields': {
            'word': {'stringValue': report.word},
            'chosung': {'stringValue': report.chosung},
            'app': {'stringValue': report.appVersion},
          },
        },
        // 받은 시각은 기기 시계가 아니라 서버 시각으로 적는다
        'updateTransforms': [
          {'fieldPath': 'at', 'setToServerValue': 'REQUEST_TIME'},
        ],
        'currentDocument': {'exists': false},
      },
    ],
  };
}
