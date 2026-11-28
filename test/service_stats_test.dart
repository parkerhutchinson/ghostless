import 'package:codename/developer/service_stats.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test("a file's ID: its name without folders or extension", () {
    const id = '3f2b8c1e9a4d4e6f8b7a1c2d3e4f5a6b';
    expect(fileIdInPath('org1/tasks/$id.png'), id);
    expect(fileIdInPath('profiles/$id.jpg'), id);
    expect(fileIdInPath('tasks/$id'), id);
    expect(fileIdInPath(id), id);
  });

  test('a file key drops the org folder in front', () {
    expect(fileKey('tasks/a.png'), 'tasks/a.png');
    expect(fileKey('org1/tasks/a.png'), 'tasks/a.png');
    expect(fileKey('a.png'), 'a.png');
  });

  test('orphans: stored files no record refers to, biggest first', () {
    final referenced = referencedKeys([
      ['tasks', 'a.png'],
      ['profiles', 'me.jpg'],
      ['backgrounds', null], // a profile with no background image
      ['backgrounds', ''],
    ]);
    expect(referenced, {'tasks/a.png', 'profiles/me.jpg'});
    final orphans = orphanFiles([
      (bucket: 'b', path: 'tasks/a.png', bytes: 10),
      (bucket: 'b', path: 'org1/profiles/me.jpg', bytes: 20),
      (bucket: 'b', path: 'tasks/old.png', bytes: 5),
      (
        bucket: 'b',
        path: 'profiles/a.png',
        bytes: 50,
      ), // same name, other folder
    ], referenced);
    expect(
      [for (final o in orphans) o.path],
      ['profiles/a.png', 'tasks/old.png'],
    );
  });

  test('connections add up per user, most first', () {
    final stats = connectionStatsFrom('60', '3', [
      ['postgres', 1],
      [null, 5],
      ['authenticator', '4'],
    ]);
    expect(stats.max, 60);
    expect(stats.reserved, 3);
    expect(stats.inUse, 10);
    expect(
      [for (final u in stats.byUser) (u.user, u.count)],
      [('Postgres itself', 5), ('authenticator', 4), ('postgres', 1)],
    );
  });
}
