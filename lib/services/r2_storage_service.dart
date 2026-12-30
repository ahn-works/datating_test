import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
// ignore: unused_import
import '../utils/image_compressor.dart';
import '../utils/server_config.dart';

enum R2UploadCategory {
  profile,
  meetupCover,
  chatPhoto,
}

class R2InvalidFileTypeException implements Exception {
  final String message;
  R2InvalidFileTypeException([this.message = '사진 파일만 올릴 수 있어요.']);

  @override
  String toString() => message;
}

/// 사진을 Cloudflare 에 올리지 못했을 때. 사진을 DB(Firestore)에 직접 넣는 대체 저장은 하지 않는다(대표 지시 2026-11-30).
class R2UploadFailedException implements Exception {
  final String message;
  R2UploadFailedException([this.message = '사진을 올리지 못했어요. 다시 시도해 주세요.']);

  @override
  String toString() => message;
}

class R2FileSizeExceededException implements Exception {
  final int sizeInBytes;
  final int maxBytes;
  R2FileSizeExceededException(this.sizeInBytes, this.maxBytes);

  @override
  String toString() => '사진이 너무 커요. ${(maxBytes / (1024 * 1024)).toStringAsFixed(0)}MB 이하로 골라 주세요.';
}

/// Cloudflare R2 고성능 사진 스토리지 서비스 (서버 Presigned URL 격리 준수)
/// - Bucket: oomu-spot
/// - S3 Secret Access Key는 브라우저나 앱에 절대 저장하지 않습니다.
/// - 인증된 사용자만 서버 프록시(/api/r2/sign-upload)를 통해 단기 만료(5분) Presigned PUT URL을 발급받아 업로드합니다.
class R2StorageService {
  static final R2StorageService _instance = R2StorageService._internal();
  factory R2StorageService() => _instance;
  R2StorageService._internal();

  static const String accountId = '81ffd88f0a14642f94a0c4206e160925';
  static const String bucketName = 'oomu-spot';
  static const String s3Host = '$accountId.r2.cloudflarestorage.com';
  static const String s3Endpoint = 'https://$s3Host/$bucketName';

  /// R2 버킷 퍼블릭 접속 도메인 (R2.dev 서브도메인 또는 사용자 커스텀 도메인)
  String publicBaseUrl = ServerConfig.r2PublicBaseUrl;

  /// 레거시 및 유닛 테스트 호환용 필드 (기본 빈 값 유지)
  String accessKeyId = '';
  String secretAccessKey = '';

  bool _isInitialized = false;

  /// Firestore app_config/r2_public 또는 dart-define에서 R2 공개 도메인 설정 로드
  Future<void> initFromFirestore() async {
    if (_isInitialized) return;
    publicBaseUrl = ServerConfig.r2PublicBaseUrl;
    try {
      final doc = await FirebaseFirestore.instance
          .collection('app_config')
          .doc('r2_public')
          .get()
          .timeout(const Duration(seconds: 3));
      if (doc.exists && doc.data() != null) {
        final data = doc.data()!;
        final pubUrl = (data['publicBaseUrl'] ?? '').toString().trim();
        // 예전 공개 주소(*.r2.dev)는 비공개로 바뀌어 401 → 업로드 서버의 보기 주소를 쓴다.
        if (pubUrl.isNotEmpty && !pubUrl.contains('.r2.dev')) {
          publicBaseUrl = pubUrl;
        }
      }
    } catch (e) {
      debugPrint('[R2 Storage] Public config load fallback: $e');
    }
    _isInitialized = true;
  }

  /// 마스킹된 시크릿 키 반환 (UI 표시용)
  String getMaskedSecretKey() {
    if (secretAccessKey.isEmpty) return '미등록';
    if (secretAccessKey.length <= 8) return '••••••••';
    return '${secretAccessKey.substring(0, 4)}••••••••${secretAccessKey.substring(secretAccessKey.length - 4)}';
  }

  /// 마스킹된 액세스 키 반환 (UI 표시용)
  String getMaskedAccessKey() {
    if (accessKeyId.isEmpty) return '미등록';
    if (accessKeyId.length <= 8) return '••••••••';
    return '${accessKeyId.substring(0, 6)}••••••••${accessKeyId.substring(accessKeyId.length - 4)}';
  }

  /// 허용된 사진 확장자 목록
  static const List<String> allowedExtensions = [
    'jpg',
    'jpeg',
    'png',
    'webp',
    'heic',
    'gif',
  ];

  /// 허용된 이미지 MIME 타입
  static const Map<String, String> mimeTypes = {
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'webp': 'image/webp',
    'heic': 'image/heic',
    'gif': 'image/gif',
  };

  /// 사진 오류를 사용자에게 보여 줄 한 줄 문장으로(앞머리·영문 오류 없이, 체크리스트 59번)
  static String userMessage(Object error) {
    if (error is R2InvalidFileTypeException ||
        error is R2UploadFailedException ||
        error is R2FileSizeExceededException) {
      return error.toString();
    }
    return '사진을 올리지 못했어요. 다시 시도해 주세요.';
  }

  /// HEIC/HEIF 파일의 ftyp 브랜드(앱·업로드 서버 같은 목록)
  static const Set<String> heicBrands = {'heic', 'heix', 'hevc', 'hevx', 'heim', 'heis', 'mif1', 'msf1'};

  /// 사진 확장자 및 매직 바이트 검증
  static bool isImageFile(String fileName, [Uint8List? bytes]) {
    final clean = fileName.trim().toLowerCase();
    final dotIndex = clean.lastIndexOf('.');
    if (dotIndex == -1 || dotIndex == clean.length - 1) return false;

    final ext = clean.substring(dotIndex + 1);
    if (!allowedExtensions.contains(ext)) return false;

    // 매직 바이트 검증
    if (bytes != null && bytes.length >= 4) {
      // JPEG: FF D8 FF
      if (bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) return true;
      // PNG: 89 50 4E 47
      if (bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E && bytes[3] == 0x47) return true;
      // GIF: 47 49 46 38
      if (bytes[0] == 0x47 && bytes[1] == 0x49 && bytes[2] == 0x46 && bytes[3] == 0x38) return true;
      // WEBP: 52 49 46 46 (RIFF) + 'WEBP'
      if (bytes[0] == 0x52 && bytes[1] == 0x49 && bytes[2] == 0x46 && bytes[3] == 0x46 &&
          bytes.length >= 12 && bytes[8] == 0x57 && bytes[9] == 0x45 && bytes[10] == 0x42 && bytes[11] == 0x50) {
        return true;
      }
      // HEIC/HEIF: 4~7번째 바이트 'ftyp' + 8~11번째 브랜드가 HEIC 계열(mp4 등 다른 ftyp 파일 거부, 체크리스트 57번)
      if (bytes.length >= 12 && bytes[4] == 0x66 && bytes[5] == 0x74 && bytes[6] == 0x79 && bytes[7] == 0x70) {
        final brand = String.fromCharCodes(bytes.sublist(8, 12));
        return heicBrands.contains(brand);
      }
      // 파일 내용이 사진 형식이 아니면 거부(이름만 .jpg 인 웹페이지 등, 체크리스트 43번)
      return false;
    }
    // 내용 없이 이름만 검사할 때는 확장자로 판단
    if (bytes != null) return false;
    return true;
  }

  /// 파일 확장자 추출
  static String getFileExtension(String fileName) {
    final clean = fileName.trim().toLowerCase();
    final dotIndex = clean.lastIndexOf('.');
    if (dotIndex != -1 && dotIndex < clean.length - 1) {
      return clean.substring(dotIndex + 1);
    }
    return 'jpg';
  }

  /// 파일 내용 앞부분으로 사진 형식(확장자)을 알아낸다. 사진이 아니면 null. (#178)
  /// 안드로이드 사진 고르기는 크기를 줄이며 내용을 JPEG/PNG 로 바꾸지만 파일 이름은 그대로 둔다.
  /// 이름으로 형식을 정하면 업로드 서버의 내용 검사(415)에 걸리므로 내용을 먼저 본다.
  static String? detectImageExtension(Uint8List bytes) {
    if (bytes.length < 4) return null;
    // JPEG: FF D8 FF
    if (bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) return 'jpg';
    // PNG: 89 50 4E 47
    if (bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E && bytes[3] == 0x47) return 'png';
    // GIF: 47 49 46 38
    if (bytes[0] == 0x47 && bytes[1] == 0x49 && bytes[2] == 0x46 && bytes[3] == 0x38) return 'gif';
    // WEBP: 'RIFF' .... 'WEBP'
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 && bytes[1] == 0x49 && bytes[2] == 0x46 && bytes[3] == 0x46 &&
        bytes[8] == 0x57 && bytes[9] == 0x45 && bytes[10] == 0x42 && bytes[11] == 0x50) {
      return 'webp';
    }
    // HEIC/HEIF: 'ftyp' + HEIC 계열 브랜드 (mp4 등 다른 ftyp 파일은 null)
    if (bytes.length >= 12 && bytes[4] == 0x66 && bytes[5] == 0x74 && bytes[6] == 0x79 && bytes[7] == 0x70) {
      final brand = String.fromCharCodes(bytes.sublist(8, 12));
      if (heicBrands.contains(brand)) return 'heic';
    }
    return null;
  }

  /// 올릴 때 쓸 확장자: 내용으로 알아낸 형식을 먼저, 모르면 파일 이름의 확장자. (#178)
  static String resolveExtension(String fileName, Uint8List bytes) {
    return detectImageExtension(bytes) ?? getFileExtension(fileName);
  }

  /// MIME 타입 반환
  static String getMimeType(String ext) {
    return mimeTypes[ext.toLowerCase()] ?? 'image/jpeg';
  }

  /// 사진 바이트를 영구적이고 기기간 완벽 호환되는 Base64 Data URL로 변환
  /// [중단] 사진을 DB 에 글자(Data URL)로 넣지 않는다. 호출되면 업로드 실패로 처리한다.
  static String toDataUrl(Uint8List bytes, String fileName) {
    throw R2UploadFailedException();
  }

  /// Firestore 1MB 문서 한도 초과 방지를 위해 사진을 고화질 경량(40~70KB) Data URL로 압축 변환
  static Future<String> toCompressedDataUrl(
    Uint8List bytes,
    String fileName, {
    int maxDimension = 520,
    double quality = 0.72,
    int maxChars = 95000,
  }) async {
    // [중단] 사진을 DB 에 글자(Data URL)로 넣지 않는다. 호출되면 업로드 실패로 처리한다.
    throw R2UploadFailedException();
  }

  /// 이미 생성된 Data URL이 Firestore 용량 한도를 초과하지 않도록 자동 경량화
  static Future<String> compressDataUrlIfOversized(
    String url, {
    int maxDimension = 520,
    double quality = 0.72,
    int maxChars = 95000,
  }) async {
    // Cloudflare 에 올라간 주소(http/https)만 통과. Data URL·기기 경로는 DB 에 넣지 않는다.
    if (url.startsWith('https://') || url.startsWith('http://')) {
      return url;
    }
    throw R2UploadFailedException();
  }

  /// S3 / R2 공개 URL 반환
  String getPublicUrl(String objectKey) {
    if (objectKey.startsWith('http://') ||
        objectKey.startsWith('https://') ||
        objectKey.startsWith('assets/')) {
      return objectKey;
    }

    if (publicBaseUrl.isNotEmpty) {
      final base = publicBaseUrl.endsWith('/') ? publicBaseUrl : '$publicBaseUrl/';
      final key = objectKey.startsWith('/') ? objectKey.substring(1) : objectKey;
      return '$base$key';
    }

    return '$s3Endpoint/$objectKey';
  }

  /// AWS SigV4 서명된 임시 GET Presigned URL 생성 (단위 테스트 및 열람 호환용)
  String generatePresignedGetUrl(String objectKey, {int expiresInSeconds = 604800}) {
    if (accessKeyId.isEmpty || secretAccessKey.isEmpty) {
      return getPublicUrl(objectKey);
    }

    final cleanKey = objectKey.startsWith('/') ? objectKey.substring(1) : objectKey;
    final now = DateTime.now().toUtc();
    final dateStamp = _formatDate(now);
    final amzDate = _formatDateTime(now);

    final credentialScope = '$dateStamp/auto/s3/aws4_request';
    final credentialParam = '$accessKeyId/$credentialScope';

    final queryParams = <String, String>{
      'X-Amz-Algorithm': 'AWS4-HMAC-SHA256',
      'X-Amz-Credential': credentialParam,
      'X-Amz-Date': amzDate,
      'X-Amz-Expires': expiresInSeconds.toString(),
      'X-Amz-SignedHeaders': 'host',
    };

    final sortedKeys = queryParams.keys.toList()..sort();
    final canonicalQueryString = sortedKeys
        .map((k) => '${Uri.encodeQueryComponent(k)}=${Uri.encodeQueryComponent(queryParams[k]!)}')
        .join('&');

    final encodedKeySegments = cleanKey.split('/').map((s) => Uri.encodeComponent(s)).join('/');
    final canonicalUri = '/$bucketName/$encodedKeySegments';
    const canonicalHeaders = 'host:$s3Host\n';
    const signedHeaders = 'host';

    final canonicalRequest = 'GET\n'
        '$canonicalUri\n'
        '$canonicalQueryString\n'
        '$canonicalHeaders\n'
        '$signedHeaders\n'
        'UNSIGNED-PAYLOAD';

    const algorithm = 'AWS4-HMAC-SHA256';
    final stringToSign = '$algorithm\n'
        '$amzDate\n'
        '$credentialScope\n'
        '${sha256.convert(utf8.encode(canonicalRequest))}';

    final signingKey = _getSignatureKey(secretAccessKey, dateStamp, 'auto', 's3');
    final signature = Hmac(sha256, signingKey).convert(utf8.encode(stringToSign)).toString();

    return 'https://$s3Host$canonicalUri?$canonicalQueryString&X-Amz-Signature=$signature';
  }

  /// 브라우저/앱 화면에서 직접 렌더링 가능한 공개 이미지 URL 반환
  String getPublicViewUrl(String storedUrl, {String? defaultFallback}) {
    if (storedUrl.isEmpty) {
      return defaultFallback ?? 'assets/images/cover_food.jpg';
    }
    if (storedUrl.startsWith('data:image')) {
      return storedUrl;
    }
    if (storedUrl.startsWith('assets/') || storedUrl.startsWith('blob:')) {
      return storedUrl;
    }

    // 1. R2 오브젝트 키 형태로 저장된 경우 (예: profiles/xxx.jpg, covers/xxx.jpg, chats/xxx.jpg, posters/xxx.jpg)
    if (storedUrl.startsWith('profiles/') ||
        storedUrl.startsWith('covers/') ||
        storedUrl.startsWith('chats/') ||
        storedUrl.startsWith('posters/') ||
        storedUrl.startsWith('/profiles/') ||
        storedUrl.startsWith('/covers/') ||
        storedUrl.startsWith('/chats/') ||
        storedUrl.startsWith('/posters/')) {
      final cleanKey = storedUrl.startsWith('/') ? storedUrl.substring(1) : storedUrl;
      if (publicBaseUrl.isNotEmpty) {
        final base = publicBaseUrl.endsWith('/') ? publicBaseUrl : '$publicBaseUrl/';
        return '$base$cleanKey';
      }
      if (accessKeyId.isNotEmpty && secretAccessKey.isNotEmpty) {
        return generatePresignedGetUrl(cleanKey);
      }
      // 자격증명 및 공개 URL이 모두 없을 때의 안전 폴백
      if (cleanKey.startsWith('profiles/')) return 'assets/images/민지.png';
      if (cleanKey.contains('cafe')) return 'assets/images/cover_cafe.jpg';
      if (cleanKey.contains('wine') || cleanKey.startsWith('posters/')) return 'assets/images/cover_wine.jpg';
      if (cleanKey.contains('run')) return 'assets/images/cover_running.jpg';
      return defaultFallback ?? 'assets/images/cover_food.jpg';
    }

    // 2. KOPIS 원본 포스터 URL (http://www.kopis.or.kr/...) 인 경우 CORS/HTTP 차단 방지용 HTTPS 프록시 변환
    if (storedUrl.contains('kopis.or.kr') && !storedUrl.contains('wsrv.nl')) {
      final httpsKopis = storedUrl.startsWith('http://')
          ? 'https://${storedUrl.substring('http://'.length)}'
          : storedUrl;
      final isGif = httpsKopis.toLowerCase().contains('.gif');
      return isGif
          ? 'https://wsrv.nl/?url=${Uri.encodeComponent(httpsKopis)}&output=gif&n=-1'
          : 'https://wsrv.nl/?url=${Uri.encodeComponent(httpsKopis)}&w=600&q=85&output=jpg';
    }

    if (storedUrl.contains('wsrv.nl')) {
      if ((storedUrl.contains('.gif') ||
              storedUrl.contains('stickers/') ||
              storedUrl.contains('giphy.com')) &&
          storedUrl.contains('&output=jpg')) {
        return storedUrl.replaceAll('&output=jpg', '&output=gif&n=-1');
      }
    }

    // 3. R2 S3 엔드포인트 URL이 저장되어 있는 경우
    if (storedUrl.contains(s3Host)) {
      final uri = Uri.tryParse(storedUrl);
      if (uri != null) {
        final pathSegments = uri.pathSegments;
        final bucketIndex = pathSegments.indexOf(bucketName);
        if (bucketIndex != -1 && bucketIndex < pathSegments.length - 1) {
          final objectKey = pathSegments.sublist(bucketIndex + 1).join('/');
          if (publicBaseUrl.isNotEmpty) {
            final base = publicBaseUrl.endsWith('/') ? publicBaseUrl : '$publicBaseUrl/';
            return '$base$objectKey';
          }
          if (accessKeyId.isNotEmpty && secretAccessKey.isNotEmpty) {
            return generatePresignedGetUrl(objectKey);
          }
          if (objectKey.startsWith('profiles/')) return 'assets/images/민지.png';
          if (objectKey.contains('cafe')) return 'assets/images/cover_cafe.jpg';
          if (objectKey.contains('wine') || objectKey.startsWith('posters/')) return 'assets/images/cover_wine.jpg';
          if (objectKey.contains('run')) return 'assets/images/cover_running.jpg';
          return defaultFallback ?? 'assets/images/cover_food.jpg';
        }
      }
    }

    return storedUrl;
  }

  /// 서버 Presigned PUT URL을 통한 고보안 R2 업로드
  Future<String> uploadImageBytes({
    required Uint8List bytes,
    required String fileName,
    required R2UploadCategory category,
  }) async {
    // 1. 사진 파일 확장자 및 매직 바이트 검증
    if (!isImageFile(fileName, bytes)) {
      throw R2InvalidFileTypeException();
    }

    // 2. 파일 용량 제한 (5MB)
    const int maxUploadBytes = 5 * 1024 * 1024;
    if (bytes.length > maxUploadBytes) {
      throw R2FileSizeExceededException(bytes.length, maxUploadBytes);
    }

    await initFromFirestore();

    final ext = resolveExtension(fileName, bytes);
    final contentType = getMimeType(ext);

    final String folder;
    switch (category) {
      case R2UploadCategory.profile:
        folder = 'profiles';
        break;
      case R2UploadCategory.meetupCover:
        folder = 'covers';
        break;
      case R2UploadCategory.chatPhoto:
        folder = 'chats';
        break;
    }

    // 3. 서버 프록시(/api/r2/sign-upload)를 통한 Presigned Upload URL 발급
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        final idToken = await user.getIdToken();
        if (idToken != null && idToken.isNotEmpty) {
          // 사진 업로드는 Cloudflare Worker(oomu-upload)로 보낸다 (Firebase 무료 플랜: 서버 함수 없음)
          final proxyBase = ServerConfig.r2UploadBaseUrl;
          final signUri = Uri.parse('$proxyBase/api/r2/sign-upload');

          final signResponse = await http
              .post(
                signUri,
                headers: {
                  'Authorization': 'Bearer $idToken',
                  'Content-Type': 'application/json',
                },
                body: jsonEncode({
                  'fileName': fileName,
                  'category': folder,
                  'mimeType': contentType,
                  'contentLength': bytes.length,
                }),
              )
              .timeout(const Duration(seconds: 10));

          if (signResponse.statusCode == 200) {
            final signData = jsonDecode(signResponse.body) as Map<String, dynamic>;
            final uploadUrl = signData['uploadUrl']?.toString();
            final publicUrl = signData['publicUrl']?.toString();

            if (uploadUrl != null && uploadUrl.isNotEmpty) {
              // 4. Presigned S3 PUT URL로 직접 업로드 (인증 헤더 없이 S3 시그니처 쿼리로 인가)
              final putResponse = await http.put(
                Uri.parse(uploadUrl),
                headers: {
                  'Content-Type': contentType,
                },
                body: bytes,
              ).timeout(const Duration(seconds: 30));

              if (putResponse.statusCode >= 200 && putResponse.statusCode < 300) {
                debugPrint('[R2 Storage] Upload SUCCESS via Presigned URL: $publicUrl');
                return publicUrl ?? getPublicUrl(signData['key'] ?? '');
              } else {
                debugPrint('[R2 Storage] Presigned PUT failed with status: ${putResponse.statusCode}');
              }
            }
          } else {
            debugPrint('[R2 Storage] Sign URL failed: ${signResponse.statusCode} - ${signResponse.body}');
          }
        }
      }
    } catch (e) {
      debugPrint('[R2 Storage] Server presign upload notice: $e');
    }

    // 5. 오프라인/게스트/서버 점검 시 사진 유실 및 Firestore 1MB 초과 방지를 위한 경량 Data URL 안전 폴백
    debugPrint('[R2 Storage] Upload to Cloudflare failed; not storing photo in DB');
    throw R2UploadFailedException();
  }

  // AWS SigV4 헬퍼 함수들
  static String _formatDate(DateTime dt) {
    return '${dt.year.toString().padLeft(4, '0')}'
        '${dt.month.toString().padLeft(2, '0')}'
        '${dt.day.toString().padLeft(2, '0')}';
  }

  static String _formatDateTime(DateTime dt) {
    return '${_formatDate(dt)}T'
        '${dt.hour.toString().padLeft(2, '0')}'
        '${dt.minute.toString().padLeft(2, '0')}'
        '${dt.second.toString().padLeft(2, '0')}Z';
  }

  static List<int> _hmacSha256(List<int> key, String data) {
    return Hmac(sha256, key).convert(utf8.encode(data)).bytes;
  }

  static List<int> _getSignatureKey(String key, String dateStamp, String regionName, String serviceName) {
    final kDate = _hmacSha256(utf8.encode('AWS4$key'), dateStamp);
    final kRegion = _hmacSha256(kDate, regionName);
    final kService = _hmacSha256(kRegion, serviceName);
    return _hmacSha256(kService, 'aws4_request');
  }

  /// 프로필 대표 사진을 바꿀 때 사진 목록(photoUrls)도 같이 맞춘다(체크리스트 44번).
  /// 옛 사진이 목록에 있으면 그 자리를, 없으면 맨 앞을 새 사진으로. 목록이 비어 있으면 [새 사진].
  static Future<List<String>> photoListWithNewAvatar(
      String uid, String newUrl, String? oldUrl) async {
    List<String> list = [];
    try {
      final snap = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get()
          .timeout(const Duration(seconds: 5));
      final raw = snap.data()?['photoUrls'];
      if (raw is List) list = raw.map((e) => e.toString()).toList();
    } catch (_) {}
    final old = (oldUrl ?? '').trim();
    final idx = old.isEmpty ? -1 : list.indexOf(old);
    if (idx >= 0) {
      list[idx] = newUrl;
    } else if (list.isEmpty) {
      list = [newUrl];
    } else if (list.first != newUrl) {
      list.insert(0, newUrl);
    }
    // 같은 사진 중복 제거(순서 유지)
    final seen = <String>{};
    return list.where((u) => u.isNotEmpty && seen.add(u)).toList();
  }

  /// 프로필 사진을 바꿀 때 옛 사진은 지우지 않는다(체크리스트 54번).
  /// 글·댓글·채팅 메시지가 작성 당시 프로필 사진 주소(authorAvatar 등)를 복사해 두기 때문에,
  /// 옛 사진을 지우면 예전 글·채팅의 작성자 사진이 깨진다. 남의 채팅방까지 찾아볼 수 없어
  /// 앱에서는 "아무 데서도 안 쓰는지"를 확인할 방법이 없으므로 보존한다.
  /// (사용자가 글·사진·메시지를 직접 지울 때는 deleteOwnPhoto 로 지운다.)
  Future<void> deleteReplacedAvatar(String? oldUrl, String newUrl) async {
    final old = (oldUrl ?? '').trim();
    if (old.isEmpty || old == newUrl.trim()) return;
    debugPrint('[R2 Storage] 옛 프로필 사진 보존(글·채팅에서 참조 가능)');
  }

  /// 내가 올린 사진을 Cloudflare 에서 지운다(글·사진 삭제, 프로필 사진 교체 시).
  /// 업로드 서버가 본인 폴더의 사진만 지우므로 남의 사진·봇 사진은 지워지지 않는다. 실패해도 화면 동작은 막지 않는다.
  Future<void> deleteOwnPhoto(String? url) async {
    final u = (url ?? '').trim();
    final base = ServerConfig.r2UploadBaseUrl;
    if (!u.startsWith('$base/f/')) return;
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;
      final idToken = await user.getIdToken();
      if (idToken == null || idToken.isEmpty) return;
      await http
          .post(
            Uri.parse('$base/api/r2/delete'),
            headers: {
              'Authorization': 'Bearer $idToken',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'url': u}),
          )
          .timeout(const Duration(seconds: 10));
    } catch (e) {
      debugPrint('[R2 Storage] delete skipped: $e');
    }
  }

  /// 회원 탈퇴 때 내가 올린 사진(프로필·모임 커버·글·채팅)을 Cloudflare 에서 모두 지운다(체크리스트 63번).
  /// 업로드 서버가 토큰 주인 폴더만 지우므로 다른 사람 사진은 지워지지 않는다.
  /// 지운 개수를 돌려주고, 실패하면 -1 (탈퇴 자체는 막지 않는다).
  Future<int> deleteAllMyPhotos() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return -1;
      final idToken = await user.getIdToken();
      if (idToken == null || idToken.isEmpty) return -1;
      final res = await http
          .post(
            Uri.parse('${ServerConfig.r2UploadBaseUrl}/api/r2/delete-mine'),
            headers: {
              'Authorization': 'Bearer $idToken',
              'Content-Type': 'application/json',
            },
            body: '{}',
          )
          .timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) return -1;
      final data = jsonDecode(res.body);
      return (data is Map && data['deleted'] is int) ? data['deleted'] as int : 0;
    } catch (e) {
      debugPrint('[R2 Storage] delete-mine skipped: $e');
      return -1;
    }
  }
}

final r2Storage = R2StorageService();
