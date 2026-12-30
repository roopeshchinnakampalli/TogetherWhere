-- A little picture and a color that people pick to stand for themselves.
-- Both are words from a short list, never a photo or free text, so there is nothing to moderate.
-- Friends on a trip can already read each other's profiles, so they see them.

alter table public.profiles
  add column avatar text check (avatar in ('fox', 'panda', 'owl', 'turtle', 'butterfly', 'octopus', 'cactus', 'melon', 'mountain', 'surfer', 'backpack', 'compass')),
  add column avatar_color text check (avatar_color in ('sun', 'coral', 'mint', 'sky', 'lilac', 'rose'));

grant update (avatar, avatar_color) on public.profiles to authenticated;
