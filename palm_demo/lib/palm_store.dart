import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:qsvpalm/qsvpalm.dart';

import 'config.dart';

class Person {
  Person(this.id, this.name, this.enrolledAt, this.templates);

  final String id;
  final String name;
  final DateTime enrolledAt;
  final List<Uint8List> templates;

  int get photoCount => templates.length;
}

/// One search result: an enrolled person and their best score.
class Match {
  const Match(this.person, this.score);

  final Person person;
  final double score;
}

/// Enrolled people on disk: names and palm templates. 1:N search compares a probe with every
/// enrolled template using the SDK's verify.
class PalmStore {
  PalmStore._(this._file, this._people);

  final File _file;
  List<Person> _people;

  static Future<PalmStore> open(Directory directory) async {
    final file = File('${directory.path}/people.json');
    var people = <Person>[];
    try {
      final saved = jsonDecode(await file.readAsString()) as List;
      people = [
        for (final p in saved)
          Person(p['id'] as String, p['name'] as String, DateTime.parse(p['enrolledAt'] as String),
              [for (final t in p['templates'] as List) base64Decode(t as String)])
      ].where((p) => p.templates.isNotEmpty && p.templates.every((t) => t.length == Config.templateSize)).toList();
    } on PathNotFoundException {
      // Nothing enrolled yet.
    } on FormatException {
      // Unreadable: start empty.
    }
    return PalmStore._(file, people);
  }

  List<Person> get people => List.unmodifiable(_people);
  int get size => _people.length;

  /// Case-insensitive lookup by name.
  Person? find(String name) {
    final clean = name.trim().toLowerCase();
    return _people.where((p) => p.name.toLowerCase() == clean).firstOrNull;
  }

  /// A name that is already enrolled gets these as extra templates; otherwise a new person.
  Future<Person> enroll(String name, List<Uint8List> templates) async {
    final existing = find(name);
    final person = existing == null
        ? Person('${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(1 << 30)}', name.trim(),
            DateTime.now(), [...templates])
        : Person(existing.id, existing.name, existing.enrolledAt, [...existing.templates, ...templates]);
    await _save([
      for (final p in _people) p.id == person.id ? person : p,
      if (existing == null) person,
    ]);
    return person;
  }

  /// Up to [maxResults] people, highest score first. A person's score is their best template's.
  Future<List<Match>> search(Uint8List probe, int maxResults) async {
    final people = _people;
    if (people.isEmpty) return const [];
    final scores = await QsvPalm.scores(probe, [for (final p in people) ...p.templates]);
    var next = 0;
    final matches = [
      for (final p in people) Match(p, [for (var i = 0; i < p.templates.length; i++) scores[next++]].reduce(max))
    ]..sort((a, b) => b.score.compareTo(a.score));
    return matches.take(maxResults).toList();
  }

  Future<void> delete(String id) => _save([..._people.where((p) => p.id != id)]);

  Future<void> clear() => _save([]);

  /// Applies a change only if it can be saved.
  Future<void> _save(List<Person> updated) async {
    await _file.parent.create(recursive: true);
    final temp = File('${_file.path}.tmp');
    await temp.writeAsString(
        jsonEncode([
          for (final p in updated)
            {
              'id': p.id,
              'name': p.name,
              'enrolledAt': p.enrolledAt.toIso8601String(),
              'templates': [for (final t in p.templates) base64Encode(t)],
            }
        ]),
        flush: true);
    await temp.rename(_file.path);
    _people = updated;
  }
}

const _firstNames = [
  'Aruzhan', 'Alikhan', 'Aigerim', 'Nursultan', 'Dana', 'Timur', 'Madina', 'Yerlan',
  'Asel', 'Daniyar', 'Kamila', 'Arman', 'Zarina', 'Bekzat', 'Aliya', 'Sanzhar',
  'Alex', 'Maria', 'David', 'Emma', 'Lucas', 'Sofia', 'Leo', 'Mia',
];

/// A random name that is not in [taken] (ignoring case), so saving it creates a new person.
String randomName(Iterable<String> taken) {
  final lowered = {for (final t in taken) t.toLowerCase()};
  final random = Random();
  while (true) {
    final name = '${_firstNames[random.nextInt(_firstNames.length)]} ${10 + random.nextInt(90)}';
    if (!lowered.contains(name.toLowerCase())) return name;
  }
}
