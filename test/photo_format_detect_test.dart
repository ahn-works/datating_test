import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/services/r2_storage_service.dart';

// #178: 안드로이드 사진 고르기는 크기를 줄이며 내용을 JPEG/PNG 로 바꾸지만 파일 이름은 그대로 둔다.
// 앱이 이름으로 형식을 정하면 업로드 서버(내용 검사)가 415 로 거절한다. 내용 앞부분으로 형식을 정한다.
Uint8List _b(List<int> head) => Uint8List.fromList([...head, ...List.filled(16, 0)]);

final _jpeg = _b([0xFF, 0xD8, 0xFF, 0xE0]);
final _png = _b([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
final _gif = _b([0x47, 0x49, 0x46, 0x38, 0x39, 0x61]);
final _webp = _b([0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0, 0x57, 0x45, 0x42, 0x50]);
final _heic = _b([0, 0, 0, 0x18, 0x66, 0x74, 0x79, 0x70, 0x68, 0x65, 0x69, 0x63]);
final _mp4 = _b([0, 0, 0, 0x18, 0x66, 0x74, 0x79, 0x70, 0x69, 0x73, 0x6F, 0x6D]);
final _html = Uint8List.fromList('<html><body>hi</body></html>'.codeUnits);

void main() {
  group('detectImageExtension — 내용 앞부분으로 형식 판별', () {
    test('다섯 형식을 알아본다', () {
      expect(R2StorageService.detectImageExtension(_jpeg), 'jpg');
      expect(R2StorageService.detectImageExtension(_png), 'png');
      expect(R2StorageService.detectImageExtension(_gif), 'gif');
      expect(R2StorageService.detectImageExtension(_webp), 'webp');
      expect(R2StorageService.detectImageExtension(_heic), 'heic');
    });
    test('사진이 아니면 null (웹페이지·mp4·너무 짧은 내용)', () {
      expect(R2StorageService.detectImageExtension(_html), isNull);
      expect(R2StorageService.detectImageExtension(_mp4), isNull);
      expect(R2StorageService.detectImageExtension(Uint8List.fromList([0xFF, 0xD8])), isNull);
      expect(R2StorageService.detectImageExtension(Uint8List(0)), isNull);
    });
  });

  group('resolveExtension — 이름과 내용이 다르면 내용을 따른다', () {
    test('이름은 .heic 인데 내용은 JPEG(고르기가 줄임) → jpg', () {
      expect(R2StorageService.resolveExtension('IMG_1.heic', _jpeg), 'jpg');
      expect(R2StorageService.getMimeType(R2StorageService.resolveExtension('IMG_1.heic', _jpeg)), 'image/jpeg');
    });
    test('이름은 .png 인데 내용은 JPEG(투명도 없는 PNG 를 줄임) → jpg', () {
      expect(R2StorageService.resolveExtension('a.png', _jpeg), 'jpg');
    });
    test('이름은 .gif 인데 내용은 PNG(줄이며 첫 장면만 남음) → png', () {
      expect(R2StorageService.resolveExtension('move.gif', _png), 'png');
    });
    test('이름과 내용이 같으면 그대로', () {
      expect(R2StorageService.resolveExtension('a.jpg', _jpeg), 'jpg');
      expect(R2StorageService.resolveExtension('a.webp', _webp), 'webp');
      expect(R2StorageService.resolveExtension('a.heic', _heic), 'heic');
      expect(R2StorageService.resolveExtension('a.gif', _gif), 'gif');
    });
    test('내용을 모르면 이름의 확장자를 쓴다(웹은 이름이 맞다)', () {
      expect(R2StorageService.resolveExtension('a.png', Uint8List.fromList([1, 2])), 'png');
      expect(R2StorageService.resolveExtension('noext', Uint8List.fromList([1, 2])), 'jpg');
    });
  });
}
