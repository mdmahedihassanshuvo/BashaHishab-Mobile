enum AccountRole { administrator, manager, resident }

class Account {
  const Account({
    required this.id,
    required this.name,
    required this.role,
    required this.mustChangePassword,
  });

  factory Account.fromJson(Map<String, dynamic> json) => Account(
    id: json['id'] as int,
    name: json['full_name'] as String? ?? '',
    role: json['is_superuser'] == true
        ? AccountRole.administrator
        : json['is_manager'] == true
        ? AccountRole.manager
        : AccountRole.resident,
    mustChangePassword: json['must_change_password'] == true,
  );

  final int id;
  final String name;
  final AccountRole role;
  final bool mustChangePassword;

  bool get canManage => role != AccountRole.resident;
  bool get canManageFinance => role == AccountRole.manager;
  String get roleLabel => switch (role) {
    AccountRole.administrator => 'Administrator',
    AccountRole.manager => 'Manager',
    AccountRole.resident => 'Resident',
  };
}
