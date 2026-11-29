-- Project resources: files attached to a project (documents, images,
-- spreadsheets), listed on its dashboard. Each is {file, name}: the file
-- kept in storage under projects/<file>, and the name it was picked with.

alter table public.projects add column if not exists "resources" jsonb;
