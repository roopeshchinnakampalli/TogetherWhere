-- More pictures to pick from. The apps hold the lists and show a letter for a word they don't know,
-- so the database now only checks that each is a short plain word. Still never a photo or free text on screen.

alter table public.profiles
  drop constraint profiles_avatar_check,
  drop constraint profiles_avatar_color_check,
  add constraint profiles_avatar_check check (avatar ~ '^[a-z]{2,20}$'),
  add constraint profiles_avatar_color_check check (avatar_color ~ '^[a-z]{2,20}$');
