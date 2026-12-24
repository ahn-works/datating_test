/// 내 글 수정 저장 때 서버로 보낼 필드(#93).
///
/// 수정 화면에서 실제로 바꾸는 필드(제목·본문·태그·사진)와 수정 시각만 담는다.
/// 수정 화면을 연 시점의 글 전체를 되쓰면, 그 사이 다른 사람이 누른 좋아요(`likes`,
/// `likedUserIds`)·댓글 수(`comments`)가 옛 값으로 돌아가므로 서버가 관리하는
/// 필드(좋아요·댓글·작성자·생성일·카테고리·위치)는 일부러 보내지 않는다.
Map<String, dynamic> buildPostEditFields({
  required String title,
  required String content,
  required String tag,
  required String? image,
  required Object updatedAt,
}) {
  return <String, dynamic>{
    'title': title,
    'content': content,
    'tag': tag,
    'image': image,
    'updatedAt': updatedAt,
  };
}
