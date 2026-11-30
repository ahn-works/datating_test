/// OOMU 서버 프록시 및 백엔드 설정 관리 클래스
class ServerConfig {
  /// Firebase Functions v2 기본 엔드포인트 (Seoul 리전: asia-northeast3, 프로젝트: test-b54fc)
  static const String defaultFunctionsUrl =
      'https://asia-northeast3-test-b54fc.cloudfunctions.net/api';

  /// 서버 프록시 기본 엔드포인트 URL
  static String get serverProxyUrl {
    const envUrl = String.fromEnvironment('OOMU_SERVER_PROXY_URL');
    if (envUrl.isNotEmpty) {
      return envUrl.endsWith('/') ? envUrl.substring(0, envUrl.length - 1) : envUrl;
    }
    return defaultFunctionsUrl;
  }

  /// 사진 업로드 서버(Cloudflare Worker oomu-upload). Firebase 무료 플랜이라 서버 함수 대신 사용.
  static const String defaultR2UploadUrl =
      'https://oomu-upload.ansimhyang60.workers.dev';

  static String get r2UploadBaseUrl {
    const envUrl = String.fromEnvironment('OOMU_R2_UPLOAD_URL');
    if (envUrl.isNotEmpty) {
      return envUrl.endsWith('/') ? envUrl.substring(0, envUrl.length - 1) : envUrl;
    }
    return defaultR2UploadUrl;
  }

  /// Cloudflare R2 퍼블릭 접속 기본 베이스 URL
  // 버킷 oomu-spot 은 공개 접근이 꺼져 있어 업로드 서버(oomu-upload)의 /f/ 주소로 사진을 보여 준다.
  static const String defaultR2PublicBaseUrl =
      'https://oomu-upload.ansimhyang60.workers.dev/f';

  static String get r2PublicBaseUrl {
    const envUrl = String.fromEnvironment('R2_PUBLIC_BASE_URL');
    if (envUrl.isNotEmpty) {
      return envUrl.endsWith('/') ? envUrl.substring(0, envUrl.length - 1) : envUrl;
    }
    return defaultR2PublicBaseUrl;
  }
}
