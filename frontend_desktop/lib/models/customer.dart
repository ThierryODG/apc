class Customer {
  final int id;
  final String code;
  final String name;
  final String? customerType;
  final String? phone;
  final String? email;
  final String? ifuNumber;
  final String? address;
  final String? city;
  final String? notes;
  final bool isActive;

  Customer({
    required this.id,
    required this.code,
    required this.name,
    this.customerType,
    this.phone,
    this.email,
    this.ifuNumber,
    this.address,
    this.city,
    this.notes,
    this.isActive = true,
  });

  factory Customer.fromJson(Map<String, dynamic> json) {
    return Customer(
      id: json['id'] as int,
      code: json['code'] as String? ?? 'CLT-000',
      name: json['name'] as String,
      customerType: json['customer_type'] as String?,
      phone: json['phone'] as String?,
      email: json['email'] as String?,
      ifuNumber: json['ifu_number'] as String?,
      address: json['address'] as String?,
      city: json['city'] as String?,
      notes: json['notes'] as String?,
      isActive: json['is_active'] != false,
    );
  }
}
