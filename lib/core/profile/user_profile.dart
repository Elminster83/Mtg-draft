/// Il profilo di chi usa l'app: si compila una volta e si usa in ogni stanza.
class UserProfile {
  const UserProfile({this.nickname = '', this.fullName = '', this.avatar = '', this.archidektUser = ''});

  /// Il nome che vedono gli amici al tavolo.
  final String nickname;

  /// Nome e cognome (facoltativo).
  final String fullName;

  /// Foto: JPEG piccolo in base64, '' se non c'e'.
  final String avatar;

  /// Nome utente di Archidekt collegato: da li' si prendono i mazzi.
  final String archidektUser;

  static const maxNicknameLength = 20;

  bool get isComplete => nickname.trim().isNotEmpty;

  UserProfile copyWith({String? nickname, String? fullName, String? avatar, String? archidektUser}) => UserProfile(
        nickname: nickname ?? this.nickname,
        fullName: fullName ?? this.fullName,
        avatar: avatar ?? this.avatar,
        archidektUser: archidektUser ?? this.archidektUser,
      );

  Map<String, dynamic> toJson() => {
        // 'name' per compatibilita' con le versioni che salvavano solo il nome.
        'name': nickname,
        'fullName': fullName,
        'avatar': avatar,
        if (archidektUser.isNotEmpty) 'archidekt': archidektUser,
      };

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
        nickname: json['name'] as String? ?? '',
        fullName: json['fullName'] as String? ?? '',
        avatar: json['avatar'] as String? ?? '',
        archidektUser: json['archidekt'] as String? ?? '',
      );
}
