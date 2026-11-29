import 'dart:io';

import 'package:codename/projects/project.dart';
import 'package:codename/projects/project_repository.dart';
import 'package:codename/tasks/task.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sync_engine/sync_engine.dart';

void main() {
  late Directory dir;
  late ProjectRepository projects;
  late List<String> deleted;
  late String pid;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('resources');
    deleted = [];
    projects = ProjectRepository(
      LocalStore.inMemory(),
      appDirectory: dir,
      onFileDeleted: deleted.add,
    );
    pid = projects.create('Acme').id;
  });
  tearDown(() => dir.deleteSync(recursive: true));

  File picked(String name, String text) =>
      File('${dir.path}/$name')..writeAsStringSync(text);

  test('resources round-trip through JSON', () {
    final p = Project(
      id: 'p',
      name: 'P',
      resources: const [Attachment(file: 'a.pdf', name: 'Brief.pdf')],
      createdAt: DateTime.utc(2026),
    );
    final back = Project.fromJson('p', p.toJson());
    expect(back.resources, p.resources);
    expect(Project.fromJson('p', {'name': 'P'}).resources, isEmpty);
  });

  test('addResources copies the files, named as picked, in order', () async {
    await projects.addResources(pid, [
      picked('Brief.pdf', 'one').path,
      picked('Plan.xlsx', 'two').path,
      picked('README', 'three').path,
    ]);
    final resources = projects.get(pid)!.resources;
    expect([for (final r in resources) r.name], [
      'Brief.pdf',
      'Plan.xlsx',
      'README',
    ]);
    expect(resources[0].extension, 'pdf');
    expect(resources[2].extension, '');
    expect(projects.resourceFile(resources[1].file).readAsStringSync(), 'two');
  });

  test('removeResource drops it and deletes its file', () async {
    await projects.addResources(pid, [picked('a.txt', 'x').path]);
    final r = projects.get(pid)!.resources.single;
    projects.removeResource(pid, r);
    expect(projects.get(pid)!.resources, isEmpty);
    expect(projects.resourceFile(r.file).existsSync(), isFalse);
    expect(deleted, [r.file]);
  });

  test('deleteUnusedResources keeps only files a project refers to', () async {
    final other = projects.create('Other').id;
    await projects.addResources(pid, [picked('a.txt', 'a').path]);
    await projects.addResources(other, [picked('b.txt', 'b').path]);
    final kept = projects.get(pid)!.resources.single.file;
    final gone = projects.get(other)!.resources.single.file;
    projects.delete(other);
    projects.deleteUnusedResources();
    expect(projects.resourceFile(kept).existsSync(), isTrue);
    expect(projects.resourceFile(gone).existsSync(), isFalse);
    expect(deleted, [gone]);
  });
}
