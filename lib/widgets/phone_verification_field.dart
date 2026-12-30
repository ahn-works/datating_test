import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../ui/oomu_tokens.dart';
import '../services/solapi_sms_service.dart';
import '../utils/global_data.dart';
import '../utils/profile_policy.dart';

/// Links a verified number to the signed-in account; never signs into a second
/// phone account or merges somebody else's account based on a typed number.
class PhoneVerificationField extends StatefulWidget {
  final TextEditingController controller;
  final ValueChanged<bool> onVerified;
  const PhoneVerificationField(
      {super.key, required this.controller, required this.onVerified});

  @override
  State<PhoneVerificationField> createState() => _PhoneVerificationFieldState();
}

/// #123: 인증을 끝낸 번호를 계정에 묶은 결과에 맞는 문구. 묶였으면 null(인증 완료로 친다).
String? phoneClaimErrorText(PhoneClaimStatus status) {
  switch (status) {
    case PhoneClaimStatus.ok:
      return null;
    case PhoneClaimStatus.alreadyRegistered:
      return '이미 다른 계정에 연결된 번호예요. 기존 계정으로 로그인해 주세요.';
    case PhoneClaimStatus.notVerified:
      return '인증 시간이 지났어요. 인증번호를 다시 받아 주세요.';
    case PhoneClaimStatus.failed:
      return '번호를 확인하지 못했어요. 잠시 후 확인 버튼을 다시 눌러 주세요.';
  }
}

class _PhoneVerificationFieldState extends State<PhoneVerificationField> {
  final _code = TextEditingController();
  String? _verificationId;
  String? _requestedNumber;
  String? _requestUid;
  ConfirmationResult? _confirmation;
  bool _busy = false;
  String? _error;
  bool _solapiVerified = false;
  // 문자 인증번호는 맞았는데 번호를 계정에 묶는 단계가 실패했을 때, 확인 버튼을 다시 눌러도 번호를 또 묻지 않게 한다(#123).
  bool _codeAccepted = false;

  bool get _verified {
    final number = normalizeKoreanMobile(widget.controller.text);
    if (number == null) return false;
    if (_solapiVerified || globalData.isPhoneVerified.value) return true;
    if (Firebase.apps.isEmpty) return false;
    final user = FirebaseAuth.instance.currentUser;
    return user != null && user.phoneNumber == number;
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  String _message(Object error) {
    if (error is FirebaseAuthException) {
      switch (error.code) {
        case 'credential-already-in-use':
        case 'account-exists-with-different-credential':
          return '이미 다른 계정에 연결된 번호예요. 기존 로그인 방법으로 접속해 주세요. 계정을 자동으로 합치지 않습니다.';
        case 'provider-already-linked':
          return '이미 번호가 연결되어 있어요. 다른 번호로 변경하려면 계정 설정을 이용해 주세요.';
        case 'invalid-verification-code':
          return '인증번호가 맞지 않아요. 다시 확인해 주세요.';
        case 'session-expired':
          return '인증 시간이 지났어요. 인증번호를 다시 받아 주세요.';
        case 'too-many-requests':
          return '요청이 많아요. 잠시 후 다시 시도해 주세요.';
        case 'operation-not-allowed':
          return '현재 휴대폰 인증을 사용할 수 없어요. 잠시 후 다시 시도해 주세요.';
      }
    }
    return '인증을 완료하지 못했어요. 연결 상태를 확인하고 다시 시도해 주세요.';
  }

  Future<void> _finish(PhoneAuthCredential credential) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.uid != _requestUid) return;
    await user.linkWithCredential(credential);
    await user.reload();
    if (!mounted || FirebaseAuth.instance.currentUser?.uid != _requestUid) {
      return;
    }
    widget.onVerified(_verified);
    setState(() {
      _busy = false;
      _error = _verified ? null : '번호가 확인되지 않았어요. 다시 시도해 주세요.';
    });
  }

  Future<void> _send() async {
    if (_busy) return;
    if (Firebase.apps.isEmpty) {
      setState(() => _error = '이 화면은 미리보기예요. 실제 앱에서 인증해 주세요.');
      return;
    }
    final number = normalizeKoreanMobile(widget.controller.text);
    final user = FirebaseAuth.instance.currentUser;
    if (number == null || user == null) {
      setState(() => _error =
          user == null ? '로그인 후 인증해 주세요.' : '010으로 시작하는 휴대폰 번호를 확인해 주세요.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _verificationId = null;
      _confirmation = null;
      _codeAccepted = false;
      _code.clear();
    });
    _requestedNumber = number;
    _requestUid = user.uid;

    // 1순위: 솔라피 (SOLAPI) SMS 발송 (서버 프록시)
    try {
      final solResult = await solapiSmsService
          .sendVerificationCode(widget.controller.text, checkDuplicate: true);
      if (solResult.isSuccess && solResult.verificationId != null) {
        if (!mounted) return;
        setState(() {
          _verificationId = solResult.verificationId;
          _busy = false;
        });
        return;
      } else if (solResult.alreadyRegistered) {
        // 다른 계정이 쓰는 번호는 문자를 보내지 않고, 다른 인증 방식으로 돌려보내지도 않는다(#123).
        if (!mounted) return;
        setState(() {
          _busy = false;
          _error = phoneClaimErrorText(PhoneClaimStatus.alreadyRegistered);
        });
        return;
      } else if (solResult.errorMessage != null &&
          solResult.errorMessage!.contains('많아요')) {
        setState(() {
          _busy = false;
          _error = solResult.errorMessage;
        });
        return;
      }
      // 서버 프록시 미응답/미배포 시 2순위 Firebase Phone Auth로 원활하게 자동 폴백
    } catch (e) {
      debugPrint('[PhoneVerification] 서버 문자 발송 실패, 다음 방법으로: ${e.runtimeType}');
    }

    // 2순위: Firebase Phone Auth 폴백
    try {
      if (kIsWeb) {
        final result = await user.linkWithPhoneNumber(number);
        if (!mounted || FirebaseAuth.instance.currentUser?.uid != _requestUid) {
          return;
        }
        setState(() {
          _confirmation = result;
          _busy = false;
        });
      } else {
        await FirebaseAuth.instance.verifyPhoneNumber(
          phoneNumber: number,
          verificationCompleted: (credential) async {
            try {
              await _finish(credential);
            } catch (e) {
              if (mounted) {
                setState(() {
                  _busy = false;
                  _error = _message(e);
                });
              }
            }
          },
          verificationFailed: (e) {
            if (mounted) {
              setState(() {
                _busy = false;
                _error = _message(e);
              });
            }
          },
          codeSent: (id, _) {
            if (mounted) {
              setState(() {
                _verificationId = id;
                _busy = false;
              });
            }
          },
          codeAutoRetrievalTimeout: (_) {},
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = _message(e);
        });
      }
    }
  }

  Future<void> _confirm() async {
    if (_busy) return;
    if (normalizeKoreanMobile(widget.controller.text) != _requestedNumber ||
        FirebaseAuth.instance.currentUser?.uid != _requestUid) {
      setState(() => _error = '번호나 계정이 변경됐어요. 인증번호를 다시 받아 주세요.');
      return;
    }
    if (!RegExp(r'^\d{6}$').hasMatch(_code.text.trim())) {
      setState(() => _error = '문자로 받은 인증번호 6자리를 입력해 주세요.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });

    // 1순위: Solapi 인증번호 검증
    if (_verificationId != null && _verificationId!.startsWith('solapi_')) {
      final ok = _codeAccepted ||
          await solapiSmsService.verifyCode(
            rawPhone: widget.controller.text,
            inputCode: _code.text.trim(),
          );
      if (!mounted) return;
      if (ok) {
        _codeAccepted = true;
        // 번호를 이 계정에 묶는 것은 서버가 한다. 다른 계정이 쓰는 번호면 여기서 멈춘다(#123).
        final claim = await solapiSmsService.claimPhone(widget.controller.text);
        if (!mounted) return;
        final claimError = phoneClaimErrorText(claim.status);
        if (claimError != null) {
          if (claim.status != PhoneClaimStatus.failed) _codeAccepted = false;
          setState(() {
            _busy = false;
            _error = claimError;
          });
          return;
        }
        final user = FirebaseAuth.instance.currentUser;
        final cleanPhone =
            solapiSmsService.normalizePhone(widget.controller.text);
        if (user != null) {
          try {
            await FirebaseFirestore.instance
                .collection('users')
                .doc(user.uid)
                .collection('private')
                .doc('contact')
                .set({
              'phone': cleanPhone,
              'phoneNumber': cleanPhone,
              'updatedAt': FieldValue.serverTimestamp(),
            }, SetOptions(merge: true));
            await FirebaseFirestore.instance
                .collection('users')
                .doc(user.uid)
                .set({
              'isPhoneVerified': true,
              'updatedAt': FieldValue.serverTimestamp(),
            }, SetOptions(merge: true));
          } catch (e) {
            debugPrint('[PhoneVerification] 인증 결과 저장 실패: ${e.runtimeType}');
          }
        }
        globalData.userPhone.value = cleanPhone;
        globalData.isPhoneVerified.value = true;
        setState(() {
          _solapiVerified = true;
          _busy = false;
          _error = null;
        });
        widget.onVerified(true);
        return;
      } else {
        setState(() {
          _busy = false;
          _error = '인증번호가 일치하지 않거나 만료됐어요.';
        });
        return;
      }
    }

    try {
      if (kIsWeb && _confirmation != null) {
        await _confirmation!.confirm(_code.text.trim());
        await FirebaseAuth.instance.currentUser?.reload();
        if (!mounted || FirebaseAuth.instance.currentUser?.uid != _requestUid) {
          return;
        }
        widget.onVerified(_verified);
        setState(() {
          _busy = false;
          _error = _verified ? null : '번호를 확인할 수 없어요.';
        });
      } else if (_verificationId != null) {
        await _finish(PhoneAuthProvider.credential(
            verificationId: _verificationId!, smsCode: _code.text.trim()));
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = _message(e);
        });
      }
    }
  }

  // 가입 화면의 다른 칸(닉네임·생년월일)과 같은 모양: 높이 52, 회색 면, 테두리 없음, 곡률 12.
  InputDecoration _fieldDecoration(String hint) => InputDecoration(
        hintText: hint,
        counterText: '',
        hintStyle: const TextStyle(
            color: OomuTokens.textMuted,
            fontWeight: FontWeight.w400,
            fontSize: OomuTokens.fs15),
        filled: true,
        fillColor: OomuTokens.surfaceMuted,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        constraints: const BoxConstraints(minHeight: 52, maxHeight: 52),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(OomuTokens.r12),
            borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(OomuTokens.r12),
            borderSide:
                const BorderSide(color: OomuTokens.coral, width: 1.5)),
      );

  static const TextStyle _fieldText = TextStyle(
      fontSize: OomuTokens.fs16,
      fontWeight: FontWeight.w600,
      color: OomuTokens.textPrimary);

  Widget _sideButton(String label, VoidCallback? onPressed) => SizedBox(
        height: 52,
        child: FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: OomuTokens.textPrimary,
            foregroundColor: Colors.white,
            minimumSize: const Size(88, 52),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(OomuTokens.r12)),
            textStyle: const TextStyle(
                fontSize: OomuTokens.fs14, fontWeight: FontWeight.w600),
          ),
          child: Text(label),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final codeSent = !_verified && (_confirmation != null || _verificationId != null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: widget.controller,
                keyboardType: TextInputType.phone,
                enabled: !_busy,
                style: _fieldText,
                decoration: _fieldDecoration('010-0000-0000'),
                onChanged: (_) {
                  widget.onVerified(_verified);
                  setState(() {
                    _error = null;
                  });
                },
              ),
            ),
            const SizedBox(width: 8),
            if (_verified)
              const SizedBox(
                height: 52,
                child: Center(
                  child: Text('휴대폰 번호 확인 완료',
                      style: TextStyle(
                          fontSize: OomuTokens.fs13,
                          fontWeight: FontWeight.w600,
                          color: OomuTokens.verified)),
                ),
              )
            else
              _sideButton(
                  _busy ? '확인 중…' : (codeSent ? '다시 받기' : '인증번호 받기'),
                  _busy ? null : _send),
          ],
        ),
        if (codeSent) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _code,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  style: _fieldText,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  decoration: _fieldDecoration('인증번호 6자리'),
                ),
              ),
              const SizedBox(width: 8),
              _sideButton('확인', _busy ? null : _confirm),
            ],
          ),
        ],
        if (_error != null)
          Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!,
                  style: const TextStyle(
                      fontSize: OomuTokens.fs13,
                      color: OomuTokens.error,
                      height: 1.5))),
        const SizedBox(height: 12),
        const Text('번호는 지금 로그인한 계정에만 연결돼요. 다른 계정에 이미 연결된 번호는 쓸 수 없어요.',
            style: TextStyle(
                fontSize: OomuTokens.fs12,
                color: OomuTokens.textMuted,
                height: 1.5)),
      ],
    );
  }
}
