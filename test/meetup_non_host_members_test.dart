import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/utils/meetup_member_helper.dart';

/// 이슈 #16 회귀 테스트: 참여 멤버 목록의 사진·이름이 사람별로 정확히 맞아야 한다.
/// 모임 문서 모양은 실제 운영 DB(12/08)의 것과 같다:
///  - members / memberAvatars 에는 호스트가 0번으로 들어 있고, memberNames 에는 호스트가 없다.
void main() {
  const hostUid = 'HOSTUID';
  const guestUid = 'GUESTUID';
  const hostAvatar = 'https://img.example/host-ai.jpg';
  const guestAvatar = 'https://img.example/guest-real.jpg';

  Map<String, dynamic> realShapedDoc() => {
        'hostUid': hostUid,
        'hostAvatar': hostAvatar,
        'members': [hostUid, guestUid],
        'participantIds': [hostUid, guestUid],
        'memberAvatars': [hostAvatar, guestAvatar],
        'memberNames': ['게스트'],
      };

  test('호스트를 뺀 참여자는 정확히 1명이고 그 사람의 사진(호스트 사진 아님)을 쓴다', () {
    final list = MeetupMemberHelper.nonHostMembers(realShapedDoc());
    expect(list.length, 1, reason: '사진 배열 길이(호스트 포함 2)로 카드를 늘리면 안 된다');
    expect(list.first.uid, guestUid);
    expect(list.first.avatar, guestAvatar,
        reason: '유저 문서가 아직 안 불러와졌을 때도 호스트의 사진이 대신 쓰이면 안 된다');
    expect(list.first.name, '게스트');
  });

  test('참여자가 늘어도 사진·이름이 같은 사람끼리 짝지어진다', () {
    final doc = realShapedDoc()
      ..['members'] = [hostUid, guestUid, 'THIRDUID']
      ..['memberAvatars'] = [hostAvatar, guestAvatar, 'https://img.example/third.jpg']
      ..['memberNames'] = ['게스트', '세번째'];
    final list = MeetupMemberHelper.nonHostMembers(doc);
    expect(list.map((e) => e.uid), [guestUid, 'THIRDUID']);
    expect(list.map((e) => e.avatar),
        [guestAvatar, 'https://img.example/third.jpg']);
    expect(list.map((e) => e.name), ['게스트', '세번째']);
  });

  test('호스트가 members 에 없고 사진 배열에도 없는 옛 문서도 그대로 짝지어진다', () {
    final doc = {
      'hostUid': hostUid,
      'hostAvatar': hostAvatar,
      'members': [guestUid],
      'memberAvatars': [guestAvatar],
      'memberNames': ['게스트'],
    };
    final list = MeetupMemberHelper.nonHostMembers(doc);
    expect(list.length, 1);
    expect(list.first.avatar, guestAvatar);
  });

  test('uid 가 없고 사진 URL 만 있는 옛 문서: 호스트 사진은 제외하고 나머지를 쓴다', () {
    final doc = {
      'hostUid': hostUid,
      'hostAvatar': hostAvatar,
      'memberAvatars': [hostAvatar, guestAvatar],
    };
    final list = MeetupMemberHelper.nonHostMembers(doc);
    expect(list.length, 1);
    expect(list.first.uid, isNull);
    expect(list.first.avatar, guestAvatar);
  });

  test('같은 uid 가 두 번 들어 있어도 한 명으로 센다', () {
    final doc = realShapedDoc()..['members'] = [hostUid, guestUid, guestUid];
    expect(MeetupMemberHelper.nonHostMembers(doc).length, 1);
  });

  test('members 가 비어 있으면 빈 목록(화면이 "아직 참여자가 없어요"를 보여줄 수 있다)', () {
    expect(MeetupMemberHelper.nonHostMembers({'hostUid': hostUid}), isEmpty);
    expect(MeetupMemberHelper.nonHostMembers(null), isEmpty);
  });

  // 대표님 결정(12/08): 참여 멤버 목록에 호스트도 같이 보인다.
  group('hostMember (호스트도 참여 멤버 목록에 보이기)', () {
    test('호스트의 uid·사진·이름을 돌려준다(참여자 사진과 섞이지 않는다)', () {
      final doc = realShapedDoc()..['host'] = '호스트닉';
      final h = MeetupMemberHelper.hostMember(doc);
      expect(h, isNotNull);
      expect(h!.uid, hostUid);
      expect(h.avatar, hostAvatar);
      expect(h.name, '호스트닉');
    });

    test('호스트 + 참여자 = 헤더의 인원 수(2명)와 목록이 같다', () {
      final doc = realShapedDoc()..['host'] = '호스트닉';
      final total = (MeetupMemberHelper.hostMember(doc) == null ? 0 : 1) +
          MeetupMemberHelper.nonHostMembers(doc).length;
      expect(total, 2);
    });

    test('해석된 호스트 uid(hostResolvedUid)가 있으면 그 값을 쓴다', () {
      final doc = {'host': '호스트닉', 'hostAvatar': hostAvatar};
      final h = MeetupMemberHelper.hostMember(doc, hostResolvedUid: 'RESOLVED');
      expect(h!.uid, 'RESOLVED');
    });

    test('호스트 정보가 전혀 없으면 null', () {
      expect(MeetupMemberHelper.hostMember({'title': 'x'}), isNull);
      expect(MeetupMemberHelper.hostMember(null), isNull);
    });
  });
}
