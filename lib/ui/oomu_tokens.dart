import 'package:flutter/material.dart';

/// OOMU 디자인 토큰. 값의 기준은 docs/OOMU_DESIGN_SYSTEM.md 입니다.
/// 화면 파일은 Color(0x..)·fontSize 숫자·BorderRadius 숫자를 직접 쓰지 말고 이 클래스만 사용합니다.
class OomuTokens {
  OomuTokens._();

  // ── 색: "따뜻한 미니멀" ──
  // 흰 바탕 + 따뜻한 먹색 글자가 화면의 90%, 코랄은 CTA·선택·마감임박에만(10% 이하).
  static const Color background = Color(0xFFFFFFFF);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceMuted = Color(0xFFF6F4F1); // 칩·검색창·구역 띠
  static const Color border = Color(0xFFEEEAE5); // 디바이더

  static const Color textPrimary = Color(0xFF1F1B18); // 제목·핵심
  static const Color textBody = Color(0xFF57514B); // 본문
  static const Color textSecondary = Color(0xFF6F6962); // 보조 본문
  static const Color textMuted = Color(0xFF8C857E); // 날짜·장소 등 보조

  static const Color coral = Color(0xFFF25767);
  static const Color coralText = Color(0xFFD9384A);
  static const Color error = Color(0xFFD9443A);
  static const Color verified = Color(0xFF2F8A6A);

  // ── 의미론적 색상 별칭 (docs/OOMU_DESIGN_SYSTEM.md) ──
  static const Color primary = coral;
  static const Color primarySubtle = Color(0xFFFDECEE);
  static const Color primaryBorder = Color(0xFFF8C9CE);
  static const Color bgCanvas = Color(0xFFFAF8F6);
  static const Color surfaceElevated = Color(0xFFF6F4F1);
  static const Color divider = Color(0xFFEEEAE5);
  static const Color lineStrong = Color(0xFFDED8D1); // 칩·아웃라인 버튼 테두리
  static const Color textTertiary = Color(0xFFA8A199); // 비활성·힌트
  static const Color mannerYellowBg = Color(0xFFFFFBEB);
  static const Color mannerYellowBorder = Color(0xFFFDE68A);
  static const Color mannerYellowText = Color(0xFFB45309);
  static const Color warningRed = Color(0xFFE53935);

  // ── 의미색(상태) 토큰: 성공·경고·정보. 강조는 코랄, 상태 표시에만 제한적으로 사용 ──
  static const Color success = verified; // 성공·인증 초록
  static const Color successBg = Color(0xFFEAF6F0); // 성공 안내 배경
  static const Color warning = Color(0xFFE8820C); // 경고·주의 주황(앰버)
  static const Color warningBg = Color(0xFFFDF1E3); // 경고 안내 배경
  static const Color info = Color(0xFF2F6BE0); // 정보 파랑
  static const Color infoBg = Color(0xFFEAF0FC); // 정보 안내 배경

  // ── 유리(Glass) — 모임 화면 전용. 대표님 승인 12/14 (#64). 그 외 화면에는 쓰지 않는다 ──
  static const Color glassFill = Color(0xB8FFFFFF); // 시트·카드 면(흰색 72%)
  static const Color glassFillSoft = Color(0x8CFFFFFF); // 보조 버튼 면(흰색 55%)
  static const Color glassBorder = Color(0xCCFFFFFF); // 유리 테두리(흰색 80%)
  static const Color glassShadow = Color(0x143C281E); // 아주 옅은 그림자
  static const Color glassBackdrop = Color(0xFFF5F4F2); // 유리 카드 뒤에 깔리는 화면 바탕
  static const double glassBlur = 24; // 뒤 배경 흐림 정도

  // ── 소셜 브랜드 컬러 ──
  static const Color kakaoYellow = Color(0xFFFEE500);
  static const Color kakaoText = Color(0xFF191919);
  static const Color naverGreen = Color(0xFF03C75A);
  static const Color naverNavy = Color(0xFF191F28); // 네이버 길찾기 버튼 등 브랜드 검정
  static const Color googleText = Color(0xFF3C3C3C);
  static const Color googleRed = Color(0xFFEA4335);
  static const Color googleYellow = Color(0xFFFBBC05);
  static const Color googleGreen = Color(0xFF34A853);
  static const Color googleBlue = Color(0xFF4285F4);

  // ── 글자 ──
  static const String fontFamily = 'Pretendard';
  static const List<String> fontFallback = [
    'Pretendard',
    'Malgun Gothic',
    'Apple SD Gothic Neo',
    'Noto Sans KR',
    'sans-serif',
  ];

  static const double fs11 = 11;
  static const double fs12 = 12;
  static const double fs13 = 13;
  static const double fs14 = 14;
  static const double fs15 = 15;
  static const double fs16 = 16;
  static const double fs17 = 17;
  static const double fs18 = 18;
  static const double fs20 = 20;
  static const double fs22 = 22;
  static const double fs24 = 24;
  static const double fs26 = 26;
  static const double fsSplash = 28;
  static const double fs32 = 32;
  static const double fs36 = 36;

  static const FontWeight w400 = FontWeight.w400;
  static const FontWeight w500 = FontWeight.w500;
  static const FontWeight w600 = FontWeight.w600;
  static const FontWeight w700 = FontWeight.w700;

  // ── 모서리 ──
  static const double r2 = 2;
  static const double r3 = 3;
  static const double r4 = 4;
  static const double r6 = 6;
  static const double r8 = 8;
  static const double r9 = 9;
  static const double r10 = 10;
  static const double r12 = 12;
  static const double r14 = 14;
  static const double r16 = 16;
  static const double r18 = 18;
  static const double r20 = 20;
  static const double r22 = 22;
  static const double r24 = 24;
  static const double r28 = 28;
  static const double rPill = 999;

  // ── 간격 ──
  static const double s4 = 4;
  static const double s6 = 6;
  static const double s8 = 8;
  static const double s12 = 12;
  static const double s16 = 16;
  static const double s20 = 20;
  static const double s24 = 24;
  static const double s32 = 32;

  static const double pagePadding = s20;
  static const double cardPadding = s16;
  static const double cardGap = s12;
  static const double sectionGap = s32;

  // ── 크기 ──
  static const double touchTarget = 48;
  static const double buttonHeight = 52;
  static const double buttonHeightSmall = 48;
  static const double inputHeight = 52;
  static const double appFrameMaxWidth = 480;

  // ── 의미론적 별칭 (Semantic Aliases) ──
  static const double spacingXs = s4;
  static const double spacingSm = s8;
  static const double spacingMd = s16;
  static const double spacingLg = s20;
  static const double spacingXl = s24;
  static const double spacingXxl = s32;

  static const double fontXs = fs12;
  static const double fontSm = fs14;
  static const double fontBase = fs16;
  static const double fontLg = fs18;
  static const double fontXl = fs22;

  static const FontWeight weightRegular = w400;
  static const FontWeight weightSemiBold = w600;
  static const FontWeight weightBold = w700;

  // 모서리: sm 8 / md 12 / lg 20 (따뜻한 미니멀 기본값)
  static const double radiusCardSm = r8;
  static const double radiusCard = r12;
  static const double radiusCardLg = r20;
  static const double radiusPill = rPill;

  static const double touchTargetMin = touchTarget;

  // ── 하단 안전 인셋 (Bottom Insets for Floating CTA / TabBar) ──
  static const double bottomBarHeight = 64;
  static const double bottomCtaHeight = 72;
  static const double listBottomWithTabs = 96;
  static const double listBottomWithCta = 104;
}

/// 공통 리스트 및 컨텐츠 하단 여백 표준 헬퍼 (플로팅 버튼·탭바 가림 방지)
class OomuInsets {
  OomuInsets._();

  static const EdgeInsets page = EdgeInsets.all(OomuTokens.pagePadding);
  static const EdgeInsets card = EdgeInsets.all(OomuTokens.cardPadding);
  static const EdgeInsets listBottomWithTabs =
      EdgeInsets.only(bottom: OomuTokens.listBottomWithTabs);
  static const EdgeInsets listBottomWithCta =
      EdgeInsets.only(bottom: OomuTokens.listBottomWithCta);
}

