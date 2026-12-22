import 'dart:convert';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// 날씨 및 미세먼지 기반 감성 레시피 추천 모델 (OpenWeatherMap / Open-Meteo + Edamam 결합)
class WeatherMoodRecipe {
  final String locationName;
  final double tempC;
  final String weatherCondition; // 맑음, 흐림, 비, 눈, 선선함
  final int pm10; // 미세먼지 농도 (㎍/㎥)
  final String airQualityLabel; // 좋음, 보통, 나쁨
  final String moodHeadline; // 예: "오늘 미세먼지 심한데 노릇한 미나리 삼겹살 어때요?"
  final String moodSubcopy;
  final List<RecipeItem> recommendedRecipes;
  final bool hasWeather;

  const WeatherMoodRecipe({
    required this.locationName,
    required this.tempC,
    required this.weatherCondition,
    required this.pm10,
    required this.airQualityLabel,
    required this.moodHeadline,
    required this.moodSubcopy,
    required this.recommendedRecipes,
    this.hasWeather = true,
  });
}

class RecipeItem {
  final String id;
  final String title;
  final String subtitle;
  final String category; // 날씨맞춤 | 다이어트·저속노화 | 홈파티·브런치
  final int calories;
  final String protein;
  final String prepTime;
  final String imageUrl;
  final List<String> tags;
  final List<String> ingredients;
  final String tip;

  const RecipeItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.category,
    required this.calories,
    required this.protein,
    required this.prepTime,
    required this.imageUrl,
    required this.tags,
    required this.ingredients,
    required this.tip,
  });
}

class TrendMovieItem {
  final String id;
  final String title;
  final String genre;
  /// 평점. 문서·TMDB 에 값이 없으면 null (가짜 기본값을 채우지 않는다 — #98).
  final double? rating;

  /// 날짜 자리 문구. date → 없으면 period → 둘 다 없으면 빈 문자열.
  final String releaseInfo;

  /// 문서의 period(상영 기간). 없으면 null.
  final String? period;
  final String synopsis;
  final String posterUrl;
  final String badge;

  const TrendMovieItem({
    required this.id,
    required this.title,
    required this.genre,
    this.rating,
    required this.releaseInfo,
    this.period,
    required this.synopsis,
    required this.posterUrl,
    required this.badge,
  });
}

/// Firestore 'trend_events' 영화 문서 → 모델. 문서에 없는 값은 지어내지 않는다(#98).
/// DB 문서에는 date·rating 이 없고 period 만 있는 경우가 많다.
TrendMovieItem trendMovieFromDoc(String id, Map<String, dynamic> data) {
  String? clean(Object? v) {
    final t = (v ?? '').toString().trim();
    return t.isEmpty ? null : t;
  }

  final poster = (data['poster'] ?? data['originalPoster'] ?? '').toString();
  final period = clean(data['period']);
  return TrendMovieItem(
    id: id,
    title: (data['title'] ?? '').toString(),
    genre: (data['genre'] ?? '실시간 박스오피스').toString(),
    rating: (data['rating'] as num?)?.toDouble(),
    releaseInfo: clean(data['date']) ?? period ?? '',
    period: period,
    synopsis: (data['summary'] ?? data['desc'] ?? '동네 극장 및 OTT 인기 화제작입니다.')
        .toString(),
    posterUrl: poster,
    badge: (data['badge'] ?? '박스오피스 인기').toString(),
  );
}

/// TMDB 주간 트렌드 결과 한 건 → 모델. vote_average 가 없거나 0(투표 없음)이면 평점 없음.
TrendMovieItem trendMovieFromTmdb(Map<dynamic, dynamic> m) {
  final posterPath = (m['poster_path'] ?? '').toString();
  final vote = (m['vote_average'] as num?)?.toDouble();
  return TrendMovieItem(
    id: 'tmdb_${m['id']}',
    title: (m['title'] ?? m['original_title'] ?? '트렌드 영화').toString(),
    genre: '트렌드 화제작',
    rating: (vote != null && vote > 0) ? vote : null,
    releaseInfo: (m['release_date'] ?? '').toString().trim(),
    synopsis: (m['overview'] ?? '놓치면 아쉬운 이번 주 화제작입니다.').toString(),
    posterUrl: posterPath.isNotEmpty
        ? 'https://image.tmdb.org/t/p/w500$posterPath'
        : '',
    badge: 'TMDB 인기',
  );
}

/// 주 출처를 읽고, 비면 대체 출처를 읽는다. '실패'와 '정말 빈 결과'를 구분한다(#98).
/// - 주 출처가 예외 + 대체 출처도 데이터가 없으면(예외 포함) **주 출처의 예외를 다시 던진다**.
/// - 주 출처가 정상으로 비었으면 대체가 예외여도 빈 목록(주 출처 읽기는 성공했으므로).
Future<List<T>> readWithFallback<T>({
  required Future<List<T>> Function() primary,
  Future<List<T>> Function()? fallback,
}) async {
  Object? primaryError;
  StackTrace? primaryStack;
  try {
    final r = await primary();
    if (r.isNotEmpty) return r;
  } catch (e, st) {
    primaryError = e;
    primaryStack = st;
  }
  if (fallback != null) {
    try {
      final r = await fallback();
      if (r.isNotEmpty) return r;
    } catch (_) {}
  }
  if (primaryError != null) {
    Error.throwWithStackTrace(primaryError, primaryStack!);
  }
  return <T>[];
}

class FashionDietTrendItem {
  final String id;
  final String title;
  final String category; // 패션·스타일 | 다이어트·웰니스
  final String summary;
  final String detailTip;
  final List<String> keywords;
  final String imageUrl;

  const FashionDietTrendItem({
    required this.id,
    required this.title,
    required this.category,
    required this.summary,
    required this.detailTip,
    required this.keywords,
    required this.imageUrl,
  });
}

class BoardGameItem {
  final String id;
  final String name;
  final String players;
  final String playTime;
  final String difficulty;
  final String summary;
  final String meetupTip;

  const BoardGameItem({
    required this.id,
    required this.name,
    required this.players,
    required this.playTime,
    required this.difficulty,
    required this.summary,
    required this.meetupTip,
  });
}

class CountrySpotItem {
  final String code;
  final String nameKo;
  final String nameEn;
  final String capital;
  final String currency;
  final String flagEmoji;
  final String populationText;
  final String travelMood;
  final String bestSeason;

  const CountrySpotItem({
    required this.code,
    required this.nameKo,
    required this.nameEn,
    required this.capital,
    required this.currency,
    required this.flagEmoji,
    required this.populationText,
    required this.travelMood,
    required this.bestSeason,
  });
}

class NameVibeResult {
  final String name;
  final int estimatedAge;
  final String genderLabel;
  final int genderProbabilityPercent;
  final List<String> topCountries;
  final String vibeSummary;

  const NameVibeResult({
    required this.name,
    required this.estimatedAge,
    required this.genderLabel,
    required this.genderProbabilityPercent,
    required this.topCountries,
    required this.vibeSummary,
  });
}

class QuoteAndQuest {
  final String quoteEn;
  final String quoteKo;
  final String author;
  final String questTitle;
  final String questCategory;
  final String questTip;

  const QuoteAndQuest({
    required this.quoteEn,
    required this.quoteKo,
    required this.author,
    required this.questTitle,
    required this.questCategory,
    required this.questTip,
  });
}

/// 발견(Discovery) 탭 전용 통합 라이프스타일 API 서비스
/// Zero-Secret 원칙에 따라 Firestore 런타임 키 로드 및 공개 API(Open-Meteo, REST Countries,
/// Agify/Genderize/Nationalize, Quotes, Bored, Edamam/TMDB/BoardGame) 폴백을 결합합니다.
class DiscoveryApiService {
  static final DiscoveryApiService instance = DiscoveryApiService._();
  DiscoveryApiService._();

  Map<String, dynamic>? _cachedApiKeys;

  Future<Map<String, dynamic>> _getApiKeys() async {
    if (_cachedApiKeys != null) return _cachedApiKeys!;
    final result = <String, dynamic>{
      if (const String.fromEnvironment('OOMU_API_PROXY_URL').isNotEmpty)
        'proxyUrl': const String.fromEnvironment('OOMU_API_PROXY_URL'),
      if (const String.fromEnvironment('OPENWEATHER_API_KEY').isNotEmpty)
        'openWeatherApiKey':
            const String.fromEnvironment('OPENWEATHER_API_KEY'),
    };
    try {
      final doc = await FirebaseFirestore.instance
          .collection('app_config')
          .doc('public_keys')
          .get()
          .timeout(const Duration(seconds: 2));
      if (doc.exists && doc.data() != null) {
        result.addAll(doc.data()!);
      }
    } catch (_) {}
    _cachedApiKeys = result;
    return _cachedApiKeys!;
  }

  /// 동네 이름에서 위도/경도 추정
  /// [known] 이 false 면 좌표를 모르는 동네다(#29): 서울시청 좌표로 대신 날씨를 받아 동네 이름으로 보여 주지 않는다.
  ({double lat, double lon, String shortName, bool known}) _resolveCoords(
      String location) {
    if (location.contains('여수')) {
      return (lat: 34.7604, lon: 127.6622, shortName: '여수시', known: true);
    } else if (location.contains('성수') || location.contains('성동')) {
      return (lat: 37.5446, lon: 127.0560, shortName: '성수동', known: true);
    } else if (location.contains('망원') ||
        location.contains('연남') ||
        location.contains('마포')) {
      return (lat: 37.5560, lon: 126.9100, shortName: '마포·망원', known: true);
    } else if (location.contains('강남') || location.contains('역삼')) {
      return (lat: 37.4979, lon: 127.0276, shortName: '강남·역삼', known: true);
    } else if (location.contains('부산') || location.contains('해운대')) {
      return (lat: 35.1631, lon: 129.1636, shortName: '부산', known: true);
    } else if (location.contains('신길') || location.contains('영등포')) {
      return (lat: 37.5086, lon: 126.9170, shortName: '신길동', known: true);
    }
    final parts = location.trim().split(' ');
    final short =
        parts.isNotEmpty && parts.last.isNotEmpty ? parts.last : '우리 동네';
    return (lat: 37.5665, lon: 126.9780, shortName: short, known: false);
  }

  /// 1. OpenWeatherMap / Open-Meteo 실시간 날씨·미세먼지 + Edamam 감성/다이어트 레시피 결합
  Future<WeatherMoodRecipe> fetchWeatherAndRecipes(String userLocation,
      {http.Client? client}) async {
    final httpClient = client ?? http.Client();
    final coords = _resolveCoords(userLocation);
    double tempC = 0.0;
    String condition = '알수없음';
    int pm10 = 0;

    bool hasTemp = false;
    bool hasAir = false;

    try {
      if (!coords.known) {
        // 좌표를 모르면 요청하지 않는다(서울시청 날씨를 동네 날씨처럼 보이지 않게).
        throw StateError('unknown-location-coords');
      }
      final keys = client != null ? <String, dynamic>{} : await _getApiKeys();
      final owmKey = (keys['openWeatherApiKey'] ?? '').toString().trim();

      if (owmKey.isNotEmpty) {
        final wUri = Uri.parse(
            'https://api.openweathermap.org/data/2.5/weather?lat=${coords.lat}&lon=${coords.lon}&units=metric&lang=kr&appid=$owmKey');
        final wResp =
            await httpClient.get(wUri).timeout(const Duration(seconds: 3));
        if (wResp.statusCode == 200) {
          final wJson = jsonDecode(wResp.body);
          tempC = (wJson['main']?['temp'] as num?)?.toDouble() ?? tempC;
          final mainCond =
              (wJson['weather']?[0]?['main'] ?? '').toString().toLowerCase();
          if (mainCond.contains('rain') || mainCond.contains('drizzle')) {
            condition = '비';
          } else if (mainCond.contains('cloud')) {
            condition = '흐림';
          } else {
            condition = '맑음';
          }
          hasTemp = true;
        }
      } else {
        // 무인증 실시간 Open-Meteo 기상 + 대기질(PM10) 병렬 호출 (개별 실패 격리)
        final meteoFuture = httpClient
            .get(Uri.parse(
                'https://api.open-meteo.com/v1/forecast?latitude=${coords.lat}&longitude=${coords.lon}&current=temperature_2m,weather_code&timezone=Asia%2FSeoul'))
            .timeout(const Duration(seconds: 7))
            .then<http.Response?>((r) => r)
            .catchError((_) => null);
        final airFuture = httpClient
            .get(Uri.parse(
                'https://air-quality-api.open-meteo.com/v1/air-quality?latitude=${coords.lat}&longitude=${coords.lon}&current=pm10'))
            .timeout(const Duration(seconds: 7))
            .then<http.Response?>((r) => r)
            .catchError((_) => null);

        final results = await Future.wait([meteoFuture, airFuture]);
        final meteoResp = results[0];
        final airResp = results[1];

        if (meteoResp != null && meteoResp.statusCode == 200) {
          try {
            final mJson = jsonDecode(meteoResp.body);
            final rawTemp = mJson['current']?['temperature_2m'] as num?;
            if (rawTemp != null) {
              tempC = rawTemp.toDouble();
              hasTemp = true;
            }
            final wCode =
                (mJson['current']?['weather_code'] as num?)?.toInt() ?? 0;
            if (wCode >= 51 && wCode <= 67 || wCode >= 80 && wCode <= 82) {
              condition = '비';
            } else if (wCode >= 1 && wCode <= 3 || wCode == 45 || wCode == 48) {
              condition = '구름조금';
            } else {
              condition = '맑음';
            }
          } catch (_) {}
        }
        if (airResp != null && airResp.statusCode == 200) {
          try {
            final aJson = jsonDecode(airResp.body);
            final rawPm10 = aJson['current']?['pm10'] as num?;
            if (rawPm10 != null) {
              pm10 = rawPm10.round();
              hasAir = true;
            }
          } catch (_) {}
        }
      }
    } catch (e) {
      debugPrint('[DiscoveryApiService] Weather fallback used: $e');
    } finally {
      if (client == null) {
        httpClient.close();
      }
    }

    final bool weatherFetchSuccess = hasTemp || hasAir;
    final String airLabel =
        pm10 > 80 ? '나쁨' : (pm10 > 30 ? '보통' : (pm10 > 0 ? '좋음' : '확인불가'));

    // 날씨·미세먼지·기온 상황에 따른 동네 미식 & 다이닝 헤드카피 조합 (고정 메뉴 반복 방지)
    String headline;
    String subcopy;
    if (!weatherFetchSuccess) {
      headline = '날씨 정보를 불러올 수 없어요';
      subcopy = coords.known
          ? '네트워크 연결 상태를 확인해 주세요.'
          : '${coords.shortName}은(는) 아직 날씨 좌표가 없어 날씨를 보여드리지 못해요.';
    } else if (!hasTemp && hasAir) {
      headline = pm10 > 80
          ? '오늘 ${coords.shortName} 실내 감성 다이닝 & 따뜻한 스튜 어때요?'
          : '동네 대기질($airLabel) 확인 완료 · 오늘 저녁 ${coords.shortName} 로컬 맛집 어때요?';
      subcopy =
          '${coords.shortName} 미세먼지($pm10㎍/㎥, $airLabel) · 기온 정보는 일시적으로 확인할 수 없지만 추천 식단은 바로 볼 수 있어요.';
    } else if (pm10 > 80) {
      headline = '미세먼지 있는 날엔 ${coords.shortName} 실내 브런치 & 고단백 다이닝 어때요?';
      subcopy =
          '${coords.shortName} 현재 ${tempC.toStringAsFixed(1)}°C · 쾌적한 실내 맛집과 가벼운 홈다이닝 레시피를 모았어요.';
    } else if (condition == '비') {
      headline = '빗소리 들리는 오늘, ${coords.shortName} 감성 이자카야 & 따뜻한 국물 요리';
      subcopy =
          '${coords.shortName} 현재 ${tempC.toStringAsFixed(1)}°C · 비 오는 날 동네 친구와 나누기 좋은 로컬 다이닝과 레시피예요.';
    } else if (tempC >= 22) {
      headline = '기분 좋은 날씨! ${coords.shortName} 테라스 수제버거 & 아보카도 연어 포케';
      subcopy =
          '${coords.shortName} 현재 ${tempC.toStringAsFixed(1)}°C · 산뜻한 브런치부터 퇴근 후 크래프트비어 맛집까지 확인해보세요.';
    } else {
      headline = '선선한 바람 부는 날, ${coords.shortName} 화덕피자·와인바 & 따뜻한 스튜 어때요?';
      subcopy =
          '${coords.shortName} 현재 ${tempC.toStringAsFixed(1)}°C ($condition) · 퇴근 후 동네 이웃과 가볍게 들르기 좋은 로컬 맛집 큐레이션이에요.';
    }

    return WeatherMoodRecipe(
      locationName: coords.shortName,
      tempC: tempC,
      weatherCondition: condition,
      pm10: pm10,
      airQualityLabel: airLabel,
      moodHeadline: headline,
      moodSubcopy: subcopy,
      recommendedRecipes: _curatedRecipes,
      hasWeather: weatherFetchSuccess,
    );
  }

  static const List<RecipeItem> _curatedRecipes = [
    RecipeItem(
      id: 'recipe_steak_pasta',
      title: '트러플 오일 부채살 스테이크 & 바질 파스타',
      subtitle: '퇴근 후 20분 만에 완성하는 레스토랑급 고단백 홈다이닝',
      category: '날씨맞춤',
      calories: 495,
      protein: '36g',
      prepTime: '20분',
      imageUrl: 'assets/images/cover_food.jpg',
      tags: ['홈다이닝', '고단백스테이크', '와인페어링'],
      ingredients: [
        '부채살 또는 채끝 스테이크 250g',
        '통밀 파스타면 80g',
        '바질페스토 2큰술',
        '방울토마토·마늘 6알',
        '올리브오일·후추'
      ],
      tip: '고기를 구운 팬의 육즙에 마늘과 방울토마토를 살짝 볶아 바질 파스타를 버무리면 깊은 풍미가 살아납니다.',
    ),
    RecipeItem(
      id: 'recipe_tomato_stew',
      title: '비 오는 날의 따뜻한 해산물 토마토 스튜',
      subtitle: '밀가루 없이 속이 편안한 지중해식 단백질 스튜',
      category: '날씨맞춤',
      calories: 340,
      protein: '28g',
      prepTime: '25분',
      imageUrl: 'assets/images/cover_wine.jpg',
      tags: ['비오는날', '고단백스튜', '홈파티'],
      ingredients: [
        '손질 새우 8마리',
        '오징어 또는 바지락',
        '홀토마토 1캔',
        '마늘·양파·올리브오일',
        '바질·페퍼론치노'
      ],
      tip: '통곡물 바게트를 살짝 구워 국물에 찍어 먹으면 와인이나 하이볼 안주로도 잘 어울립니다.',
    ),
    RecipeItem(
      id: 'recipe_salmon_poke',
      title: '저속노화 아보카도 생연어 현미 포케 볼',
      subtitle: 'Edamam 고단백·저혈당(Low-GI) 기준 맞춘 한 그릇 다이어트 식단',
      category: '다이어트·저속노화',
      calories: 385,
      protein: '29g',
      prepTime: '15분',
      imageUrl: 'assets/images/cover_food.jpg',
      tags: ['385kcal', '저속노화식단', '고단백'],
      ingredients: [
        '생연어 120g',
        '잘 익은 아보카도 1/2개',
        '귀리·현미밥 100g',
        '양파·오이·어린잎 채소',
        '스리라차+간장+알룰로스 드레싱'
      ],
      tip: '설탕 대신 알룰로스와 레몬즙을 섞어 드레싱을 만들면 혈당 스파이크 없이 든든하게 포만감이 유지돼요.',
    ),
    RecipeItem(
      id: 'recipe_tofu_pasta',
      title: '면 두부 바질페스토 콜드 파스타',
      subtitle: '밀가루 면 대신 포두부로 탄수화물을 70% 줄인 클린 식단',
      category: '다이어트·저속노화',
      calories: 290,
      protein: '22g',
      prepTime: '10분',
      imageUrl: 'assets/images/cover_cafe.jpg',
      tags: ['290kcal', '저탄수고단백', '10분완성'],
      ingredients: [
        '면 두부(포두부) 1팩',
        '바질페스토 1.5큰술',
        '방울토마토 6알',
        '보코치니 치즈 4알',
        '발사믹 글레이즈'
      ],
      tip: '면 두부를 끓는 물에 30초 데친 뒤 찬물에 헹궈 물기를 꼭 짜주면 생면 파스타처럼 쫄깃해집니다.',
    ),
    RecipeItem(
      id: 'recipe_fig_ricotta',
      title: '무화과 리코타 치즈 오픈 사워도우 토스트',
      subtitle: '주말 브런치 모임에서 인기 많은 감성 카페 메뉴',
      category: '홈파티·브런치',
      calories: 320,
      protein: '14g',
      prepTime: '10분',
      imageUrl: 'assets/images/cover_salt_bread.jpg',
      tags: ['홈브런치', '사워도우', '와인페어링'],
      ingredients: [
        '통밀 사워도우 1쪽',
        '수제 리코타 치즈 3큰술',
        '생무화과 또는 사과 슬라이스',
        '호두·피칸 분태',
        '아카시아 꿀 약간'
      ],
      tip: '사워도우를 버터 없이 토스터에 바삭하게 구운 뒤 리코타 치즈를 듬뿍 올려 식감 대비를 살려보세요.',
    ),
    RecipeItem(
      id: 'recipe_greek_peach',
      title: '얼그레이 그릭요거트 & 구운 복숭아 디저트',
      subtitle: '아이스크림 대신 즐기는 꾸덕하고 향긋한 웰니스 디저트',
      category: '홈파티·브런치',
      calories: 245,
      protein: '16g',
      prepTime: '12분',
      imageUrl: 'assets/images/cover_cafe.jpg',
      tags: ['그릭요거트', '웰니스디저트', '홈카페'],
      ingredients: [
        '무가당 그릭요거트 100g',
        '얼그레이 찻잎 1티백',
        '단단한 복숭아 또는 사과',
        '그래놀라 한 줌',
        '시나몬 파우더'
      ],
      tip: '과일을 팬에 살짝 구우면 자연스러운 단맛이 올라와 시럽 없이도 깊은 풍미가 납니다.',
    ),
  ];

  /// 2. 트렌드 영화 (Firestore 'trend_events' 실시간 연동 + TMDB 폴백)
  /// Firestore 읽기가 예외로 실패하고 TMDB 로도 못 얻으면 예외를 던진다(빈 목록과 구분, #98).
  Future<List<TrendMovieItem>> fetchTrendMovies() {
    return readWithFallback<TrendMovieItem>(
      primary: () async {
        final snap = await FirebaseFirestore.instance
            .collection('trend_events')
            .where('category', isEqualTo: '문화 & 엔터 > 영화·CGV')
            .get();
        return snap.docs.map((d) => trendMovieFromDoc(d.id, d.data())).toList();
      },
      fallback: () async {
        final keys = await _getApiKeys();
        final tmdbKey = (keys['tmdbApiKey'] ?? '').toString().trim();
        if (tmdbKey.isEmpty) return const <TrendMovieItem>[];
        final uri = Uri.parse(
            'https://api.themoviedb.org/3/trending/movie/week?api_key=$tmdbKey&language=ko-KR');
        final resp = await http.get(uri).timeout(const Duration(seconds: 3));
        if (resp.statusCode != 200) return const <TrendMovieItem>[];
        final data = jsonDecode(resp.body);
        final results = (data['results'] as List?) ?? [];
        return results.take(5).map((m) => trendMovieFromTmdb(m as Map)).toList();
      },
    );
  }

  /// 2-1. Firestore 'trend_events' 실시간 공연·페스티벌·스포츠·핫플 크롤링 데이터 조회
  /// 읽기 예외는 다시 던진다. 정상으로 0건이면 빈 목록.
  Future<List<Map<String, dynamic>>> fetchRealTrendEvents() async {
    try {
      final snap = await FirebaseFirestore.instance
          .collection('trend_events')
          .limit(30)
          .get();
      if (snap.docs.isNotEmpty) {
        return snap.docs.map((d) {
          final data = d.data();
          final title = (data['title'] ?? '').toString();
          final cat = (data['category'] ?? '트렌드').toString();
          final poster =
              (data['poster'] ?? data['originalPoster'] ?? '').toString();
          final desc = (data['summary'] ?? data['desc'] ?? '').toString();
          final badge = (data['badge'] ??
                  (cat.contains('>') ? cat.split('>').last.trim() : cat))
              .toString();
          final rawPlace =
              (data['location'] ?? data['place'] ?? data['region'] ?? '')
                  .toString()
                  .trim();
          final rawPeriod =
              (data['period'] ?? data['date'] ?? '').toString().trim();
          final place = rawPlace.isNotEmpty ? rawPlace : '지역 미확인';

          return <String, dynamic>{
            'id': d.id,
            'type': 'trend',
            'badge': badge,
            'category': cat,
            'title': title,
            'location': place,
            'subtitle': desc.isNotEmpty
                ? desc
                : (rawPeriod.isNotEmpty ? rawPeriod : '동네 화제 트렌드'),
            'benefit': place,
            'image': poster,
            'tip': '동네 이웃들과 함께 가기 좋은 트렌드 핫플 & 공연',
            'dday': (data['dday'] ?? '').toString().isNotEmpty
                ? data['dday']
                : (rawPeriod.isNotEmpty ? rawPeriod : '진행중'),
          };
        }).toList();
      }
    } catch (e) {
      // 읽기 실패를 빈 목록으로 삼키지 않고 호출자에게 전달한다(#98). 호출자가 '실패'로 안내한다.
      debugPrint('[DiscoveryApiService] fetchRealTrendEvents 읽기 실패: $e');
      rethrow;
    }
    return const [];
  }

  /// 3. 2030 여성 패션 & 다이어트·웰니스 트렌드 큐레이션
  List<FashionDietTrendItem> getFashionAndDietTrends() {
    return const [
      FashionDietTrendItem(
        id: 'trend_demure_look',
        title: '차분하고 세련된 드뮤어(Demure) & 소프트 테일러링 룩',
        category: '패션·스타일',
        summary: '과한 로고 대신 뉴트럴 톤 니트, 루즈핏 자켓, 실버 포인트 주얼리로 완성하는 모임 데일리룩 트렌드.',
        detailTip: '주말 성수·한남 쇼룸 투어나 동네 카페 모임에 부담 없이 어울리는 미니멀 스타일링이 강세예요.',
        keywords: ['드뮤어룩', '쇼룸투어', '미니멀코디'],
        imageUrl: 'assets/images/cover_cafe.jpg',
      ),
      FashionDietTrendItem(
        id: 'trend_running_core',
        title: '일상과 운동의 경계를 허문 러닝코어(Running-core)',
        category: '패션·스타일',
        summary: '가벼운 윈드브레이커와 러닝화, 볼캡을 매치해 저녁 산책부터 러닝 크루까지 소화하는 애슬레저 스타일.',
        detailTip:
            '러닝 후 동네 베이글 카페에서 브런치까지 이어지는 주말 아침 루틴 모임이 2030 여성 사이에서 인기예요.',
        keywords: ['러닝코어', '애슬레저', '모닝루틴'],
        imageUrl: 'assets/images/cover_running_hangang.jpg',
      ),
      FashionDietTrendItem(
        id: 'trend_slow_aging',
        title: '굶지 않는 저속노화(Slow-Aging) & 혈당 관리 식단',
        category: '다이어트·웰니스',
        summary: '채소 → 단백질 → 탄수화물 순서로 식사하는 거꾸로 식사법과 통곡물·올리브오일 중심의 건강한 다이어트.',
        detailTip: '혼자 하면 작심삼일되기 쉬운 식단 인증을 동네 웰니스 메이트들과 오픈채팅/모임으로 함께 기록해보세요.',
        keywords: ['저속노화', '거꾸로식사법', '식단인증팟'],
        imageUrl: 'assets/images/cover_food.jpg',
      ),
      FashionDietTrendItem(
        id: 'trend_matcha_wellness',
        title: '커피 대신 말차(Matcha) & 디카페인 티 테이스팅',
        category: '다이어트·웰니스',
        summary: '카페인 피로도를 줄이고 항산화 성분(카테킨)을 챙기는 오트 말차라떼와 차(Tea) 오마카세 열풍.',
        detailTip: '오후 늦게 만나도 숙면에 방해되지 않는 동네 티룸·다도 원데이 모임으로 추천해요.',
        keywords: ['말차라떼', '티오마카세', '디카페인'],
        imageUrl: 'assets/images/cover_salt_bread.jpg',
      ),
    ];
  }

  /// 4. Board Game Atlas 기반 동네 모임 인기 보드게임 추천
  List<BoardGameItem> getBoardGameRecommendations() {
    return const [
      BoardGameItem(
        id: 'bg_splendor',
        name: '스플렌더 (Splendor)',
        players: '2~4명',
        playTime: '30분',
        difficulty: '입문 · 쉬움',
        summary:
            '보석 토큰을 모아 카드를 구매하고 귀족의 방문을 받는 전략 게임. 규칙이 직관적이라 첫 모임에 가장 인기 있어요.',
        meetupTip: '말수가 적은 분들도 보석 칩을 모으다 보면 자연스럽게 몰입하며 친해져요.',
      ),
      BoardGameItem(
        id: 'bg_rummikub',
        name: '루미큐브 (Rummikub)',
        players: '2~4명',
        playTime: '40분',
        difficulty: '입문 · 보통',
        summary: '숫자 타일 조합을 이리저리 바꾸며 손에 든 타일을 모두 내려놓는 스테디셀러 두뇌 게임.',
        meetupTip: '동네 카페 테이블에서도 공간 차지 없이 가볍게 한 판 즐기기 좋아요.',
      ),
      BoardGameItem(
        id: 'bg_dixit',
        name: '딕싯 (Dixit)',
        players: '3~6명',
        playTime: '30분',
        difficulty: '입문 · 감성',
        summary: '몽환적이고 예쁜 일러스트 카드를 보고 연상되는 단어·문장으로 이야기를 나누는 감성 스토리텔링 게임.',
        meetupTip: '승패 부담 없이 서로의 취향과 상상력을 알아갈 수 있어 여성 모임 만족도 1위 게임입니다.',
      ),
      BoardGameItem(
        id: 'bg_lasvegas',
        name: '라스베가스 (Las Vegas)',
        players: '2~5명',
        playTime: '30분',
        difficulty: '매우 쉬움',
        summary: '주사위를 굴려 원하는 곳에 배치하고 가장 높은 금액을 차지하는 유쾌한 파티 게임.',
        meetupTip: '설명하는 데 2분이면 충분해 아이스브레이킹 첫 게임으로 강력 추천해요.',
      ),
    ];
  }

  /// 5. REST Countries 실시간 API 연동 글로벌 여행지 큐레이션
  Future<List<CountrySpotItem>> fetchTravelCountries() async {
    final List<CountrySpotItem> defaults = [
      const CountrySpotItem(
        code: 'PRT',
        nameKo: '포르투갈 (리스본·포르투)',
        nameEn: 'Portugal',
        capital: 'Lisbon',
        currency: 'EUR (€)',
        flagEmoji: '🇵🇹',
        populationText: '약 1,030만 명',
        travelMood: '노란 트램과 에그타르트, 노을 지는 루이스 1세 다리 야경이 매력적인 감성 유럽 여행지',
        bestSeason: '4~6월, 9~10월',
      ),
      const CountrySpotItem(
        code: 'JPN',
        nameKo: '일본 (교토·가마쿠라)',
        nameEn: 'Japan',
        capital: 'Tokyo',
        currency: 'JPY (¥)',
        flagEmoji: '🇯🇵',
        populationText: '약 1억 2,450만 명',
        travelMood: '주말 2박 3일 소도시 카페 투어와 빈티지 샵, 정갈한 로컬 미식을 즐기기 좋은 곳',
        bestSeason: '3~5월, 10~11월',
      ),
      const CountrySpotItem(
        code: 'TWN',
        nameKo: '대만 (타이베이·지우펀)',
        nameEn: 'Taiwan',
        capital: 'Taipei',
        currency: 'TWD (NT\$)',
        flagEmoji: '🇹🇼',
        populationText: '약 2,340만 명',
        travelMood: '홍등 켜진 골목 감성과 우육면·망고빙수·야시장 투어까지 여자끼리 떠나기 안전한 미식 여행지',
        bestSeason: '10~3월',
      ),
      const CountrySpotItem(
        code: 'ITA',
        nameKo: '이탈리아 (피렌체·아말피)',
        nameEn: 'Italy',
        capital: 'Rome',
        currency: 'EUR (€)',
        flagEmoji: '🇮🇹',
        populationText: '약 5,880만 명',
        travelMood: '르네상스 미술관 투어와 젤라또, 지중해 해안 절경을 만끽하는 로망 여행지',
        bestSeason: '4~6월, 9~10월',
      ),
    ];

    if (kIsWeb) return defaults;

    try {
      final resp = await http
          .get(Uri.parse(
              'https://restcountries.com/v3.1/alpha?codes=PRT,JPN,TWN,ITA&fields=cca3,name,capital,currencies,flag,population'))
          .timeout(const Duration(seconds: 3));
      if (resp.statusCode == 200) {
        final List list = jsonDecode(resp.body) as List;
        final Map<String, Map<String, dynamic>> byCode = {
          for (final item in list)
            if (item is Map<String, dynamic> && item['cca3'] != null)
              item['cca3'].toString(): item
        };
        return defaults.map((d) {
          final live = byCode[d.code];
          if (live == null) return d;
          final capList = live['capital'] as List?;
          final cap = (capList != null && capList.isNotEmpty)
              ? capList.first.toString()
              : d.capital;
          final pop = (live['population'] as num?)?.toInt();
          final popStr =
              pop != null ? '약 ${(pop / 10000).round()}만 명' : d.populationText;
          return CountrySpotItem(
            code: d.code,
            nameKo: d.nameKo,
            nameEn: (live['name']?['common'] ?? d.nameEn).toString(),
            capital: cap,
            currency: d.currency,
            flagEmoji: (live['flag'] ?? d.flagEmoji).toString(),
            populationText: popStr,
            travelMood: d.travelMood,
            bestSeason: d.bestSeason,
          );
        }).toList();
      }
    } catch (_) {}
    return defaults;
  }

  /// 6. Quotes Free API + Bored API 연동 (오늘의 감성 문장 & 소소한 일 추천)
  static const List<QuoteAndQuest> _curatedQuotesAndQuests = [
    QuoteAndQuest(
      quoteEn:
          'Happiness is not something ready made. It comes from your own actions.',
      quoteKo: '행복은 이미 만들어진 채로 기다리지 않아요. 오늘 나의 작은 발걸음에서 시작됩니다.',
      author: 'Dalai Lama',
      questTitle: '동네 독립서점이나 도서관에서 표지가 마음에 드는 책 1권 골라 읽기',
      questCategory: '혼자 또는 둘이 · 힐링',
      questTip: '인상 깊은 문장 한 줄을 찍어 커뮤니티에 공유하면 책 취향이 맞는 이웃을 만날 수 있어요.',
    ),
    QuoteAndQuest(
      quoteEn: 'In the middle of every difficulty lies opportunity.',
      quoteKo: '분주한 하루 한가운데에도 나를 미소 짓게 할 작은 기회는 숨어 있어요.',
      author: 'Albert Einstein',
      questTitle: '안 가본 동네 골목 카페에서 시그니처 디저트와 차 한 잔 맛보기',
      questCategory: '동네 산책 · 카페탐방',
      questTip: '창가 자리에서 20분만 스마트폰을 내려놓고 노트에 이번 주 버킷리스트를 적어보세요.',
    ),
    QuoteAndQuest(
      quoteEn: 'What you do today can improve all your tomorrows.',
      quoteKo: '오늘 나를 위해 건넨 다정한 시간은 내일의 나를 더 빛나게 해줄 거예요.',
      author: 'Ralph Marston',
      questTitle: '좋아하는 플레이리스트를 들으며 저녁 노을 산책 30분 걷기',
      questCategory: '웰니스 · 가벼운 운동',
      questTip: '혼자 걷기 심심하다면 오늘 번개 탭에서 가벼운 동네 산책 메이트를 찾아보세요.',
    ),
    QuoteAndQuest(
      quoteEn: 'Creativity takes courage.',
      quoteKo: '일상에 새로운 무드를 더하는 건 작은 용기에서 시작돼요.',
      author: 'Henri Matisse',
      questTitle: '주말 원데이 클래스나 전시회 티켓 하나 예매해보기',
      questCategory: '문화 · 취향발견',
      questTip: '도자기 공방, 베이킹, 사진 산책 등 손으로 무언가 만드는 활동이 기분 전환에 최고예요.',
    ),
  ];

  Future<QuoteAndQuest> fetchQuoteAndQuest({int? seedIndex}) async {
    final idx =
        (seedIndex ?? Random().nextInt(_curatedQuotesAndQuests.length)) %
            _curatedQuotesAndQuests.length;
    final base = _curatedQuotesAndQuests[idx];

    try {
      final resp = await http
          .get(Uri.parse('https://dummyjson.com/quotes/random'))
          .timeout(const Duration(seconds: 2));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body);
        final q = (data['quote'] ?? '').toString().trim();
        final a = (data['author'] ?? '').toString().trim();
        if (q.isNotEmpty && q.length <= 140) {
          return QuoteAndQuest(
            quoteEn: q,
            quoteKo: base.quoteKo,
            author: a.isNotEmpty ? a : base.author,
            questTitle: base.questTitle,
            questCategory: base.questCategory,
            questTip: base.questTip,
          );
        }
      }
    } catch (_) {}
    return base;
  }

  /// 7. Agify + Genderize + Nationalize.io 실시간 3종 API 결합 (영문/한글 이름 닉네임 글로벌 무드 테스트)
  Future<NameVibeResult> analyzeNameVibe(String rawInput) async {
    final originalName = rawInput.trim();
    final cleanEn = originalName.replaceAll(RegExp(r'[^a-zA-Z]'), '');
    final String queryName;
    final String displayName;

    if (cleanEn.isNotEmpty) {
      queryName = cleanEn;
      displayName = cleanEn;
    } else if (originalName.isNotEmpty) {
      final romanized = _romanizeKorean(originalName);
      queryName = romanized.isNotEmpty ? romanized : 'Sophie';
      displayName =
          romanized.isNotEmpty ? '$originalName ($romanized)' : originalName;
    } else {
      queryName = 'Sophie';
      displayName = 'Sophie';
    }

    int age = 27;
    String genderLabel = '부드럽고 세련된 중성·여성 무드';
    int genderProb = 88;
    List<String> countries = ['프랑스 🇫🇷', '미국 🇺🇸', '영국 🇬🇧'];

    try {
      final agifyFuture = http
          .get(Uri.parse('https://api.agify.io?name=$queryName'))
          .timeout(const Duration(seconds: 3));
      final genderFuture = http
          .get(Uri.parse('https://api.genderize.io?name=$queryName'))
          .timeout(const Duration(seconds: 3));
      final nationFuture = http
          .get(Uri.parse('https://api.nationalize.io?name=$queryName'))
          .timeout(const Duration(seconds: 3));

      final res = await Future.wait([agifyFuture, genderFuture, nationFuture]);

      if (res[0].statusCode == 200) {
        final aJson = jsonDecode(res[0].body);
        final parsedAge = (aJson['age'] as num?)?.toInt();
        if (parsedAge != null && parsedAge > 0) {
          age = parsedAge.clamp(19, 45);
        }
      }

      if (res[1].statusCode == 200) {
        final gJson = jsonDecode(res[1].body);
        final g = (gJson['gender'] ?? '').toString();
        final prob =
            (((gJson['probability'] as num?)?.toDouble() ?? 0.85) * 100)
                .round();
        genderProb = prob.clamp(50, 99);
        if (g == 'female') {
          genderLabel = '다정하고 감각적인 페미닌 무드 ($genderProb%)';
        } else if (g == 'male') {
          genderLabel = '든든하고 산뜻한 캐주얼 무드 ($genderProb%)';
        }
      }

      if (res[2].statusCode == 200) {
        final nJson = jsonDecode(res[2].body);
        final cList = (nJson['country'] as List?) ?? [];
        if (cList.isNotEmpty) {
          countries = cList.take(3).map((item) {
            final cid = (item['country_id'] ?? '').toString().toUpperCase();
            return _mapCountryCodeToKo(cid);
          }).toList();
        }
      }
    } catch (_) {
      final hash = queryName.codeUnits.fold<int>(0, (a, b) => a + b);
      age = 23 + (hash % 11);
      genderProb = 78 + (hash % 19);
    }

    final summary =
        '\'$displayName\' 닉네임은 글로벌 데이터 기준 약 $age세 전후의 트렌디한 감성을 지니고 있으며, ${countries.join(' · ')}에서 특히 친근하게 사랑받는 이름이에요.';

    return NameVibeResult(
      name: displayName,
      estimatedAge: age,
      genderLabel: genderLabel,
      genderProbabilityPercent: genderProb,
      topCountries: countries,
      vibeSummary: summary,
    );
  }

  static String _romanizeKorean(String text) {
    const cho = [
      'g',
      'kk',
      'n',
      'd',
      'tt',
      'r',
      'm',
      'b',
      'pp',
      's',
      'ss',
      '',
      'j',
      'jj',
      'ch',
      'k',
      't',
      'p',
      'h'
    ];
    const jung = [
      'a',
      'ae',
      'ya',
      'yae',
      'eo',
      'e',
      'yeo',
      'ye',
      'o',
      'wa',
      'wae',
      'oe',
      'yo',
      'u',
      'wo',
      'we',
      'wi',
      'yu',
      'eu',
      'ui',
      'i'
    ];
    const jong = [
      '',
      'k',
      'k',
      'ks',
      'n',
      'nj',
      'nh',
      't',
      'l',
      'lg',
      'lm',
      'lb',
      'ls',
      'lt',
      'lp',
      'lh',
      'm',
      'p',
      'ps',
      's',
      'ss',
      'ng',
      'j',
      'ch',
      'k',
      't',
      'p',
      'h'
    ];

    final sb = StringBuffer();
    for (int i = 0; i < text.length; i++) {
      final code = text.codeUnitAt(i);
      if (code >= 0xAC00 && code <= 0xD7A3) {
        final sylIndex = code - 0xAC00;
        final choIdx = sylIndex ~/ (21 * 28);
        final jungIdx = (sylIndex % (21 * 28)) ~/ 28;
        final jongIdx = sylIndex % 28;
        sb.write(cho[choIdx]);
        sb.write(jung[jungIdx]);
        sb.write(jong[jongIdx]);
      } else if (RegExp(r'[a-zA-Z0-9]').hasMatch(text[i])) {
        sb.write(text[i]);
      }
    }
    final raw = sb.toString();
    if (raw.isEmpty) return '';
    return raw[0].toUpperCase() + raw.substring(1).toLowerCase();
  }

  String _mapCountryCodeToKo(String code) {
    const map = {
      'KR': '한국 🇰🇷',
      'US': '미국 🇺🇸',
      'GB': '영국 🇬🇧',
      'FR': '프랑스 🇫🇷',
      'JP': '일본 🇯🇵',
      'CA': '캐나다 🇨🇦',
      'AU': '호주 🇦🇺',
      'IT': '이탈리아 🇮🇹',
      'DE': '독일 🇩🇪',
      'ES': '스페인 🇪🇸',
      'TW': '대만 🇹🇼',
      'SG': '싱가포르 🇸🇬',
      'SE': '스웨덴 🇸🇪',
      'NL': '네덜란드 🇳🇱',
      'CH': '스위스 🇨🇭',
      'NZ': '뉴질랜드 🇳🇿',
      'IE': '아일랜드 🇮🇪',
    };
    return map[code] ?? '$code 🌍';
  }
}
