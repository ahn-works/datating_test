import 'package:flutter/material.dart';

import '../ui/oomu_tokens.dart';

/// '내 모임' 카드 아래쪽의 장소·시간·인원 줄.
class MyMeetupMeta extends StatelessWidget {
  const MyMeetupMeta({
    super.key,
    required this.location,
    required this.date,
    required this.members,
  });

  final String location;
  final String date;
  final String members;

  static const TextStyle _text = TextStyle(
      fontSize: OomuTokens.fs13, color: OomuTokens.textSecondary);

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.location_on_outlined,
                size: 16, color: OomuTokens.textSecondary),
            const SizedBox(width: 4),
            Flexible(
              child: Text(location,
                  style: _text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        const SizedBox(height: 8),
        // 자리가 모자라면 시간을 자르지 않고 인원을 다음 줄로 내린다.
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.access_time,
                      size: 16, color: OomuTokens.textSecondary),
                  const SizedBox(width: 4),
                  Flexible(child: Text(date, style: _text)),
                ],
              ),
              Text(members,
                  style: _text.copyWith(fontWeight: FontWeight.bold)),
            ],
          ),
        ),
      ],
    );
  }
}
