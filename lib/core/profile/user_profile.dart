/// Il profilo di chi usa l'app: si compila una volta e si usa in ogni stanza.
class UserProfile {
  const UserProfile({this.nickname = '', this.fullName = '', this.avatar = ''});

  /// Il nome che vedono gli amici al tavolo.
  final String nickname;

  /// Nome e cognome (facoltativo).
  final String fullName;

  /// Foto: JPEG piccolo in base64, '' se non c'e'.
  final String avatar;

  static const maxNicknameLength = 20;

  bool get isComplete => nickname.trim().isNotEmpty;

  UserProfile copyWith({String? nickname, String? fullName, String? avatar}) => UserProfile(
        nickname: nickname ?? this.nickname,
        fullName: fullName ?? this.fullName,
        avatar: avatar ?? this.avatar,
      );

  Map<String, dynamic> toJson() => {
        // 'name' per compatibilita' con le versioni che salvavano solo il nome.
        'name': nickname,
        'fullName': fullName,
        'avatar': avatar,
      };

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
        nickname: json['name'] as String? ?? '',
        fullName: json['fullName'] as String? ?? '',
        avatar: json['avatar'] as String? ?? '',
      );
}
