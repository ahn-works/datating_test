import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import '../ui/oomu_tokens.dart';
import '../utils/global_data.dart';

/// read 가 true 가 아닌 알림 개수.
int countUnreadNotifications(Iterable<Map<String, dynamic>> items) =>
    items.where((d) => d['read'] != true).length;

/// 종 아이콘 위 배지 문구. 0건이면 null(숨김), 9건 넘으면 '9+'.
String? unreadBadgeText(int count) {
  if (count <= 0) return null;
  return count > 9 ? '9+' : '$count';
}

/// 홈 종 아이콘 위에 안 읽은 알림 수를 얹는다. 로그인 전·오류일 때는 배지 없이 아이콘만 보인다.
class NotificationBellBadge extends StatelessWidget {
  final Widget child;
  const NotificationBellBadge({super.key, required this.child});

  Stream<QuerySnapshot<Map<String, dynamic>>>? _stream() {
    if (Firebase.apps.isEmpty || globalData.isGuest) return null;
    final uid = globalData.activeUserId.trim();
    if (uid.isEmpty) return null;
    return FirebaseFirestore.instance
        .collection('notifications')
        .where('userId', isEqualTo: uid)
        .limit(50)
        .snapshots();
  }

  @override
  Widget build(BuildContext context) {
    final stream = _stream();
    if (stream == null) return child;
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: stream,
      builder: (context, snapshot) {
        final docs = snapshot.data?.docs;
        final text = docs == null
            ? null
            : unreadBadgeText(
                countUnreadNotifications(docs.map((d) => d.data())));
        if (text == null) return child;
        return Stack(clipBehavior: Clip.none, children: [
          child,
          Positioned(
            top: -6,
            right: -8,
            child: Container(
              constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: OomuTokens.coral,
                borderRadius: BorderRadius.circular(OomuTokens.r8),
              ),
              child: Text(text,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: OomuTokens.fs11,
                      height: 1.2,
                      fontWeight: FontWeight.w700)),
            ),
          ),
        ]);
      },
    );
  }
}
