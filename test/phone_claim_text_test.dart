import 'package:flutter_test/flutter_test.dart';
import 'package:oomu_app/services/solapi_sms_service.dart';
import 'package:oomu_app/widgets/phone_verification_field.dart';

void main() {
  // #123: 번호가 내 계정에 묶였을 때만 인증된 것으로 친다. 그 밖의 결과는 이유를 알려 준다.
  test('묶였으면 문구가 없다(null)', () {
    expect(phoneClaimErrorText(PhoneClaimStatus.ok), isNull);
  });

  test('다른 계정이 쓰는 번호는 로그인 안내를 준다', () {
    expect(phoneClaimErrorText(PhoneClaimStatus.alreadyRegistered),
        '이미 다른 계정에 연결된 번호예요. 기존 계정으로 로그인해 주세요.');
  });

  test('인증이 만료됐거나 서버가 안 되면 각각 다시 할 방법을 알려 준다', () {
    expect(phoneClaimErrorText(PhoneClaimStatus.notVerified),
        '인증 시간이 지났어요. 인증번호를 다시 받아 주세요.');
    expect(phoneClaimErrorText(PhoneClaimStatus.failed),
        '번호를 확인하지 못했어요. 잠시 후 확인 버튼을 다시 눌러 주세요.');
  });
}
