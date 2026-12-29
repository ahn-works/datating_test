import 'meetup_schedule.dart';

/// 호스트를 뺀 참여자 한 명의 표시 정보. 사진·이름은 유저 문서를 못 불러왔을 때 쓰는 대체값이다.
class NonHostMember {
  const NonHostMember({this.uid, this.avatar = '', this.name = ''});
  final String? uid;
  final String avatar;
  final String name;
}

/// 모임 정원(capacity) 및 참여 인원(attendance), 카드 표시용 members 문자열을
/// 안전하고 일관되게 정규화하는 헬퍼 클래스입니다.
/// 실DB에서 members가 List<UID> 또는 '2/4' String, 또는 누락된 경우를 완벽히 포괄합니다.
class MeetupMemberHelper {
  /// 호스트 한 명의 표시 정보(참여 멤버 목록의 맨 위 카드용). 정보가 전혀 없으면 null.
  /// 사진은 `hostAvatar`(호스트 본인 것)만 쓰고 `memberAvatars` 와 섞지 않는다.
  static NonHostMember? hostMember(
    Map<String, dynamic>? meetup, {
    String? hostResolvedUid,
  }) {
    if (meetup == null) return null;
    final uidRaw = (hostResolvedUid != null && hostResolvedUid.trim().isNotEmpty)
        ? hostResolvedUid.trim()
        : (meetup['hostUid'] ?? meetup['hostId'] ?? meetup['creatorId'] ?? '')
            .toString()
            .trim();
    final name = (meetup['host'] ?? '').toString().trim();
    final avatar = (meetup['hostAvatar'] ?? '').toString().trim();
    if (uidRaw.isEmpty && name.isEmpty && avatar.isEmpty) return null;
    return NonHostMember(
        uid: uidRaw.isEmpty ? null : uidRaw, avatar: avatar, name: name);
  }

  /// 호스트를 제외한 참여자 목록(사람별로 uid·사진·이름이 짝지어짐). 순서는 members 순서.
  ///
  /// 실제 문서 모양(12/08): `members`·`memberAvatars` 는 **호스트가 0번**이고
  /// `memberNames` 에는 호스트가 없다. 그래서 배열 길이를 그대로 카드 수로 쓰거나
  /// 같은 번호끼리 짝지으면 호스트의 사진이 참여자 카드에 쓰이거나 카드가 하나 더 생긴다(#16).
  static List<NonHostMember> nonHostMembers(
    Map<String, dynamic>? meetup, {
    String? hostResolvedUid,
  }) {
    if (meetup == null) return const [];
    List<String> strings(dynamic v) => v is List
        ? v.map((e) => e == null ? '' : e.toString().trim()).toList()
        : <String>[];

    final hostUid = (meetup['hostUid'] ?? meetup['hostId'] ?? meetup['creatorId'] ?? '')
        .toString()
        .trim();
    final hostAvatar = (meetup['hostAvatar'] ?? '').toString().trim();
    bool isHost(String s) =>
        s.isNotEmpty &&
        (s == hostUid || (hostResolvedUid != null && hostResolvedUid.isNotEmpty && s == hostResolvedUid));

    final rawUids = strings(meetup['members']).where((s) => s.isNotEmpty).toList();
    final all = rawUids.isNotEmpty
        ? rawUids
        : strings(meetup['participantIds']).where((s) => s.isNotEmpty).toList();
    final avatars = strings(meetup['memberAvatars']);
    final names = strings(meetup['memberNames']);

    // uid 목록이 있는 일반적인 경우
    if (all.isNotEmpty) {
      final hostIdx = all.indexWhere(isHost);
      final nonHostCount = all.where((s) => !isHost(s)).toSet().length;
      // 사진 배열이 uid 목록과 같은 길이면 같은 번호끼리, 호스트만 빠진 길이면 호스트 칸을 건너뛴 번호끼리.
      String avatarFor(int allIdx, int nonHostIdx) {
        if (avatars.length == all.length && allIdx < avatars.length) return avatars[allIdx];
        if (avatars.length == nonHostCount && nonHostIdx < avatars.length) return avatars[nonHostIdx];
        return '';
      }

      String nameFor(int allIdx, int nonHostIdx) {
        if (names.length == all.length && allIdx < names.length) return names[allIdx];
        if (names.length == nonHostCount && nonHostIdx < names.length) return names[nonHostIdx];
        return '';
      }

      final out = <NonHostMember>[];
      final seen = <String>{};
      int nonHostIdx = 0;
      for (int i = 0; i < all.length; i++) {
        final uid = all[i];
        if (isHost(uid) || i == hostIdx) continue;
        if (!seen.add(uid)) continue;
        var av = avatarFor(i, nonHostIdx);
        if (av.isNotEmpty && av == hostAvatar) av = ''; // 호스트 사진이 참여자에게 잘못 짝지어진 경우는 쓰지 않는다
        out.add(NonHostMember(uid: uid, avatar: av, name: nameFor(i, nonHostIdx)));
        nonHostIdx++;
      }
      return out;
    }

    // uid 가 하나도 없는 옛 문서: 사진 URL 만 있고, 호스트 사진은 제외한다.
    // 이름은 사진과 같은 번호로 짝짓되, 사진·이름 배열이 같은 길이면(둘 다 호스트가 0번인 봇 모임)
    // 사진의 원래 번호를 그대로 쓴다. 그렇지 않으면 호스트를 뺀 번호로 짝짓는다.
    final sameLength = avatars.length == names.length;
    final out = <NonHostMember>[];
    final seenAvatars = <String>{};
    int nonHostIdx = 0;
    for (int i = 0; i < avatars.length; i++) {
      final a = avatars[i];
      if (a.isEmpty || (hostAvatar.isNotEmpty && a == hostAvatar)) continue;
      if (!seenAvatars.add(a)) continue;
      final nameIdx = sameLength ? i : nonHostIdx;
      out.add(NonHostMember(
          avatar: a, name: nameIdx < names.length ? names[nameIdx] : ''));
      nonHostIdx++;
    }
    return out;
  }

  /// 모임의 최대 정원을 반환합니다.
  /// 우선순위: maxMembers -> capacity -> maxParticipants -> members('X/Y')의 Y -> memberCount 숫자 -> 기본값 4
  static int parseCapacity(Map<String, dynamic>? data) {
    if (data == null) return 4;

    // 1. maxMembers
    final maxMembers = data['maxMembers'];
    if (maxMembers is num && maxMembers > 0) return maxMembers.toInt();
    if (maxMembers is String) {
      final parsed = int.tryParse(maxMembers.replaceAll(RegExp(r'[^0-9]'), ''));
      if (parsed != null && parsed > 0) return parsed;
    }

    // 2. capacity
    final cap = data['capacity'];
    if (cap is num && cap > 0) return cap.toInt();
    if (cap is String) {
      final parsed = int.tryParse(cap.replaceAll(RegExp(r'[^0-9]'), ''));
      if (parsed != null && parsed > 0) return parsed;
    }

    // 3. maxParticipants
    final maxPart = data['maxParticipants'];
    if (maxPart is num && maxPart > 0) return maxPart.toInt();
    if (maxPart is String) {
      final parsed = int.tryParse(maxPart.replaceAll(RegExp(r'[^0-9]'), ''));
      if (parsed != null && parsed > 0) return parsed;
    }

    // 4. members 문자열 'X/Y'에서 Y 추출
    final rawMembers = data['members'];
    if (rawMembers is String && rawMembers.contains('/')) {
      final parts = rawMembers.split('/');
      if (parts.length >= 2) {
        final parsed =
            int.tryParse(parts.last.replaceAll(RegExp(r'[^0-9]'), ''));
        if (parsed != null && parsed > 0) return parsed;
      }
    }

    // 5. memberCount ('4명', '정원 4명' 등)
    final memberCount = data['memberCount'];
    if (memberCount is num && memberCount > 0) return memberCount.toInt();
    if (memberCount is String) {
      final match = RegExp(r'(\d+)')
          .allMatches(memberCount)
          .map((m) => m.group(1))
          .lastOrNull;
      if (match != null) {
        final parsed = int.tryParse(match);
        if (parsed != null && parsed > 0) return parsed;
      }
    }

    return 4;
  }

  /// 모임의 현재 참여 인원수를 반환합니다.
  /// 우선순위: participantIds.length -> members가 List면 length -> members가 'X/Y'면 X -> members가 숫자면 숫자 -> 기본값 1
  static int parseAttendance(Map<String, dynamic>? data) {
    if (data == null) return 1;

    final seats = data['occupiedSeats'];
    if (seats is int && seats > 0) return seats;

    // 1. participantIds 배열
    final partIds = data['participantIds'];
    if (partIds is List && partIds.isNotEmpty) {
      return partIds.length;
    }

    // 2. members 필드
    final rawMembers = data['members'];
    if (rawMembers is List) {
      return rawMembers.length;
    }
    if (rawMembers is num && rawMembers > 0) {
      return rawMembers.toInt();
    }
    if (rawMembers is String) {
      final str = rawMembers.trim();
      if (str.contains('/')) {
        final parts = str.split('/');
        final parsed =
            int.tryParse(parts.first.replaceAll(RegExp(r'[^0-9]'), ''));
        if (parsed != null && parsed >= 0) return parsed;
      } else {
        final parsed = int.tryParse(str.replaceAll(RegExp(r'[^0-9]'), ''));
        if (parsed != null && parsed >= 0) return parsed;
      }
    }

    // 3. currentMembers
    final current = data['currentMembers'];
    if (current is num && current >= 0) return current.toInt();

    return 1;
  }

  /// 모임 카드 및 상세 화면에 표시할 '참여인원/정원' (예: '2/4') 문자열을 반환합니다.
  /// - members가 List면 '${list.length}/${정원}'
  /// - members가 'X/Y' 형태의 String이면 그대로 반환
  /// - 누락되거나 기타 형식이면 '${attendance}/${capacity}'로 포맷팅
  static String formatMembersLabel(Map<String, dynamic>? data,
      {String fallback = '2/4'}) {
    if (data == null) return fallback;
    final rawMembers = data['members'];
    final cap = parseCapacity(data);

    if (rawMembers is List) {
      final count = rawMembers.length;
      return '$count/$cap';
    }

    if (rawMembers is String) {
      final str = rawMembers.trim();
      if (str.contains('/')) {
        return str;
      }
      if (str.isNotEmpty && !str.startsWith('[')) {
        final numOnly = int.tryParse(str.replaceAll(RegExp(r'[^0-9]'), ''));
        if (numOnly != null) {
          return '$numOnly/$cap';
        }
        return str;
      }
    }

    if (rawMembers is num) {
      return '${rawMembers.toInt()}/$cap';
    }

    final att = parseAttendance(data);
    return '$att/$cap';
  }

  /// 잔여석 계산 문자열 반환 (예: '2자리 남음', '모집 마감')
  static String calcRemainingSeats(Map<String, dynamic>? data,
      {String fallback = '잔여석 있음'}) {
    if (data == null) return fallback;
    if (isClosed(data)) return '모집 마감';
    final cap = parseCapacity(data);
    final att = parseAttendance(data);
    final diff = cap - att;
    if (diff <= 0) return '모집 마감';
    return '$diff자리 남음';
  }

  /// 내가 모임장인가(uid, 옛 문서는 방장 닉네임). '내 모임 > 내가 연 모임' 탭과 같은 기준.
  static bool isHostedByMe(Map<String, dynamic> data,
      {required String uid, String nick = ''}) {
    final hostUid = hostUidOf(data);
    // 방장 uid 가 적혀 있으면 uid 로만 본다. 닉네임은 겹칠 수 있어, 닉네임이 같다고
    // 남의 모임을 내가 연 모임으로 보지 않는다(#157). 닉네임은 uid 가 없는 옛 문서에서만 쓴다.
    if (hostUid.isNotEmpty) return uid.isNotEmpty && hostUid == uid;
    return nick.isNotEmpty && hostNameOf(data) == nick;
  }

  /// 방장 uid(옛 문서는 creatorId). 없으면 빈 문자열.
  static String hostUidOf(Map<String, dynamic> data) =>
      (data['hostUid'] ?? data['creatorId'] ?? '').toString();

  /// 방장 닉네임(옛 문서는 host). 없으면 빈 문자열.
  static String hostNameOf(Map<String, dynamic> data) =>
      (data['hostName'] ?? data['host'] ?? '').toString();

  /// 내가 모임장이 아닌 모임의 참여자인가. '내 모임 > 참여 예정' 탭의 기준(이슈 #30).
  static bool isGuestMember(Map<String, dynamic> data,
      {required String uid, String nick = ''}) {
    List<String> asList(dynamic v) =>
        v is List ? v.map((e) => e.toString()).toList() : const <String>[];
    final members = asList(data['members']);
    final participantIds = asList(data['participantIds']);
    final isMember = (uid.isNotEmpty &&
            (members.contains(uid) || participantIds.contains(uid))) ||
        (nick.isNotEmpty && members.contains(nick));
    return isMember && !isHostedByMe(data, uid: uid, nick: nick);
  }

  /// MY '참여한 모임' 숫자: 참여 중인 남의 모임 + 내가 연 모임(대표님 결정 2026-12-24).
  /// 나간 방은 빼고, 같은 모임은 1번만 센다.
  static int countJoinedMeetups(
    Iterable<Map<String, dynamic>> meetups, {
    required String uid,
    String nick = '',
    bool Function(String id)? isLeft,
    // 차단한 방장의 모임은 '내 모임' 탭에서 숨기므로 숫자에서도 뺀다(#157).
    bool Function(String hostUid, String hostName)? isHostBlocked,
  }) {
    final seen = <String>{};
    for (final m in meetups) {
      final id = (m['id'] ?? '').toString();
      if (id.isEmpty || seen.contains(id)) continue;
      if (isLeft != null && isLeft(id)) continue;
      if (isHostBlocked != null && isHostBlocked(hostUidOf(m), hostNameOf(m))) {
        continue;
      }
      if (isHostedByMe(m, uid: uid, nick: nick) ||
          isGuestMember(m, uid: uid, nick: nick)) {
        seen.add(id);
      }
    }
    return seen.length;
  }

  /// 모임 마감 여부 판별 (호스트 마감, 정원 초과, 또는 마감일 도래 시에만 true)
  static bool isClosed(Map<String, dynamic>? data) {
    if (data == null) return false;
    if (data['status'] == 'closed' || data['closedByHost'] == true ||
        data['isClosed'] == true ||
        data['closed'] == true) {
      return true;
    }
    // 정원 충족 여부 (정원이 찼을 때만 인원 마감)
    final cap = parseCapacity(data);
    final att = parseAttendance(data);
    if (cap > 0 && att >= cap) {
      return true;
    }
    // 마감 기한 초과 여부
    final dl = DateTime.tryParse((data['deadline'] ?? '').toString());
    if (dl != null && dl.isBefore(DateTime.now())) {
      return true;
    }
    // 모임 시간이 이미 지남 (scheduledAt, 없으면 날짜 글자 기준, 체크리스트 82번)
    if (MeetupSchedule.isPast(data)) {
      return true;
    }
    return false;
  }

  /// 모임 마감 사유 반환 (마감이 아니면 null)
  static String? closeReason(Map<String, dynamic>? data) {
    if (data == null) return null;
    if (data['closedByHost'] == true) return '호스트가 모집을 마감했어요';
    final cap = parseCapacity(data);
    final att = parseAttendance(data);

    if (data['isClosed'] == true ||
        data['closed'] == true ||
        (data['status'] ?? '').toString().toLowerCase() == 'closed') {
      final dl = DateTime.tryParse((data['deadline'] ?? '').toString());
      if (dl != null && dl.isBefore(DateTime.now())) return '모집 마감일이 지났어요';
      if (att >= cap) return '정원이 다 찼어요';
      if (MeetupSchedule.isPast(data)) return '모임 시간이 지났어요';
      return '모집이 마감됐어요';
    }
    final dl = DateTime.tryParse((data['deadline'] ?? '').toString());
    if (dl != null && dl.isBefore(DateTime.now())) return '모집 마감일이 지났어요';
    if (cap > 0 && att >= cap) {
      return '정원이 다 찼어요';
    }
    if (MeetupSchedule.isPast(data)) return '모임 시간이 지났어요';
    return null;
  }

  /// 모임 상태 한글 라벨 ('모집 중' 또는 '마감')
  static String formatStatusLabel(Map<String, dynamic>? data) {
    return isClosed(data) ? '마감' : '모집 중';
  }
}

