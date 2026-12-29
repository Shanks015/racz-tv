class Genre {
  const Genre({required this.id, required this.name});

  final int id;
  final String name;

  factory Genre.fromJson(Map<String, dynamic> json) {
    return Genre(
      id: (json['id'] as num).toInt(),
      name: (json['name'] as String?) ?? '',
    );
  }
}
