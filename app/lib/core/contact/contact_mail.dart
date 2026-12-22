import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// "문의하기": 메일 앱을 열고 제목과 기기 정보를 미리 채운다. 다음 앱에서도 재사용.
///
/// 본문에 넣는 정보(앱 버전, Android 버전, 기기 모델)는 개인정보처리방침 2-1에 적은 항목과 같아야 한다.
/// 메일 앱이 없으면 주소를 클립보드에 복사하고 안내한다.
///
/// [topic]은 제목에, [message]는 본문 맨 위에 미리 채울 내용.
Future<void> openContactMail(
  BuildContext context, {
  required String email,
  required String appName,
  String topic = '문의',
  String message = '문의 내용을 적어 주세요.\n\n',
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final body = '$message\n\n${await _deviceInfo()}';
  // mailto 쿼리는 공백을 +가 아닌 %20으로 써야 메일 앱에서 깨지지 않는다
  final query = 'subject=${Uri.encodeComponent('[$appName] $topic')}&body=${Uri.encodeComponent(body)}';
  final uri = Uri.parse('mailto:$email?$query');

  var opened = false;
  try {
    opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    opened = false;
  }
  if (opened) return;

  await Clipboard.setData(ClipboardData(text: email));
  messenger.showSnackBar(SnackBar(content: Text('메일 앱을 찾지 못해 주소를 복사했어요. $email')));
}

Future<String> _deviceInfo() async {
  var appVersion = '';
  var android = '';
  var model = '';
  try {
    final info = await PackageInfo.fromPlatform();
    appVersion = '${info.version} (${info.buildNumber})';
  } catch (_) {}
  try {
    if (defaultTargetPlatform == TargetPlatform.android) {
      final a = await DeviceInfoPlugin().androidInfo;
      android = '${a.version.release} (SDK ${a.version.sdkInt})';
      model = '${a.manufacturer} ${a.model}';
    }
  } catch (_) {}

  return [
    '아래 정보는 문제 확인에 쓰여요. 원하지 않으면 지우고 보내셔도 돼요.',
    '앱 버전: $appVersion',
    'Android 버전: $android',
    '기기 모델: $model',
  ].join('\n');
}
