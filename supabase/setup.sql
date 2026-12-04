-- Gift Exchange Draw: database setup for Supabase
-- Paste this whole file into Supabase > SQL Editor > New query, then press Run.
-- Safe to run again: it replaces the functions and only adds the guest list if it is empty.

create table if not exists gx_people (
  id serial primary key,
  name text not null unique,
  code text not null unique,
  giftee_id int references gx_people(id) on delete set null,
  seen boolean not null default false,
  wish1 text not null default '',
  wish2 text not null default '',
  wish3 text not null default '',
  fails int not null default 0
);
create table if not exists gx_settings (
  id int primary key default 1 check (id = 1),
  admin_pass text not null
);

-- Nobody can read or change the tables directly; the page only uses the functions below.
alter table gx_people enable row level security;
alter table gx_settings enable row level security;
revoke all on gx_people, gx_settings from anon, authenticated;

insert into gx_settings (id, admin_pass) values (1, 'pau777') on conflict (id) do nothing;

insert into gx_people (name, code)
select * from (values
  ('Ludivina','Kiwi527'),
  ('Dominguito Sr.','Jackfruit967'),
  ('Menie','Melon681'),
  ('Willy','Banana836'),
  ('Jasmin','Lime486'),
  ('Zara','Durian550'),
  ('Jaira','Orange687'),
  ('Perquil','Peach952'),
  ('Angie','Coconut313'),
  ('Aquil','Calamansi501'),
  ('Gian','Fig423'),
  ('Amir','Pineapple533'),
  ('Dom 2','Guava542'),
  ('Belle','Strawberry800'),
  ('Dylan','Apricot898'),
  ('Ying','Santol757'),
  ('Henry','Atis317'),
  ('Kyla','Plum418'),
  ('Zia','Lemon284'),
  ('Kari','Avocado691'),
  ('Pau','Mango482'),
  ('Oyoy','Lychee110'),
  ('Ann','Blueberry786'),
  ('Boboy','Rambutan309'),
  ('Bea','Lanzones511'),
  ('Lorna','Cherry237'),
  ('Ruel','Papaya604'),
  ('CJ','Grape356')
) v(name, code)
where not exists (select 1 from gx_people);

create or replace function gx_norm(t text) returns text language sql immutable as
$$ select upper(regexp_replace(coalesce(t,''), '[^A-Za-z0-9]', '', 'g')) $$;

create or replace function gx_check_admin(p_pass text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from gx_settings where admin_pass = p_pass) then
    raise exception 'wrong_passcode';
  end if;
end $$;

-- Everyone: list of names and whether names are drawn
create or replace function gx_names() returns json
language sql security definer set search_path = public as $$
  select json_build_object(
    'drawn', exists (select 1 from gx_people) and not exists (select 1 from gx_people where giftee_id is null),
    'people', coalesce((select json_agg(json_build_object('name', name, 'seen', seen) order by id) from gx_people), '[]'::json))
$$;

-- Everyone: open your own tag with your code
create or replace function gx_reveal(p_name text, p_code text) returns json
language plpgsql security definer set search_path = public as $$
declare me gx_people; g gx_people;
begin
  select * into me from gx_people where name = p_name;
  if not found then raise exception 'unknown_name'; end if;
  if me.fails >= 30 then return json_build_object('error', 'locked'); end if;
  if gx_norm(me.code) <> gx_norm(p_code) then
    update gx_people set fails = fails + 1 where id = me.id;
    return json_build_object('error', 'wrong_code');
  end if;
  update gx_people set seen = true, fails = 0 where id = me.id;
  if me.giftee_id is null then raise exception 'not_drawn'; end if;
  select * into g from gx_people where id = me.giftee_id;
  return json_build_object(
    'giftee', g.name,
    'wishes', json_build_array(g.wish1, g.wish2, g.wish3),
    'mine', json_build_array(me.wish1, me.wish2, me.wish3));
end $$;

-- Everyone: save your own 3 wishes (needs your code)
create or replace function gx_save_wishes(p_name text, p_code text, w1 text, w2 text, w3 text) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  update gx_people set wish1 = left(coalesce(w1,''), 80), wish2 = left(coalesce(w2,''), 80), wish3 = left(coalesce(w3,''), 80)
   where name = p_name and gx_norm(code) = gx_norm(p_code) and fails < 30;
  if not found then raise exception 'wrong_code'; end if;
  return true;
end $$;

-- Admin: everything, including codes
create or replace function gx_admin(p_pass text) returns json
language plpgsql security definer set search_path = public as $$
begin
  perform gx_check_admin(p_pass);
  return json_build_object(
    'drawn', exists (select 1 from gx_people) and not exists (select 1 from gx_people where giftee_id is null),
    'people', coalesce((select json_agg(json_build_object('name', name, 'code', code, 'seen', seen, 'locked', fails >= 30) order by id) from gx_people), '[]'::json));
end $$;

create or replace function gx_admin_add(p_pass text, p_names text[]) returns json
language plpgsql security definer set search_path = public as $$
declare n text; c text;
  fruits text[] := array['Apple','Mango','Banana','Grape','Cherry','Lemon','Peach','Pear','Melon','Kiwi','Papaya','Guava','Lychee','Orange','Plum','Coconut','Pineapple','Avocado','Lime','Durian','Rambutan','Calamansi','Strawberry','Lanzones','Chico','Santol','Atis','Blueberry','Apricot','Fig','Jackfruit','Watermelon'];
begin
  perform gx_check_admin(p_pass);
  foreach n in array p_names loop
    n := left(btrim(regexp_replace(n, '\s+', ' ', 'g')), 40);
    continue when n = '' or exists (select 1 from gx_people where lower(name) = lower(n));
    loop
      c := fruits[1 + floor(random() * array_length(fruits, 1))::int] || (100 + floor(random() * 900)::int)::text;
      exit when not exists (select 1 from gx_people where gx_norm(code) = gx_norm(c));
    end loop;
    insert into gx_people (name, code) values (n, c);
  end loop;
  update gx_people set giftee_id = null, seen = false where id is not null;
  return gx_admin(p_pass);
end $$;

create or replace function gx_admin_remove(p_pass text, p_name text) returns json
language plpgsql security definer set search_path = public as $$
begin
  perform gx_check_admin(p_pass);
  update gx_people set giftee_id = null, seen = false where id is not null;
  delete from gx_people where name = p_name;
  return gx_admin(p_pass);
end $$;

-- Admin: random draw where nobody gets themselves
create or replace function gx_admin_draw(p_pass text) returns json
language plpgsql security definer set search_path = public as $$
declare ids int[]; sh int[]; i int; ok boolean; tries int := 0;
begin
  perform gx_check_admin(p_pass);
  select array_agg(id order by id) into ids from gx_people;
  if coalesce(array_length(ids, 1), 0) < 3 then raise exception 'need_three'; end if;
  loop
    tries := tries + 1;
    select array_agg(x order by random()) into sh from unnest(ids) x;
    ok := true;
    for i in 1 .. array_length(ids, 1) loop
      if ids[i] = sh[i] then ok := false; exit; end if;
    end loop;
    exit when ok or tries > 5000;
  end loop;
  if not ok then raise exception 'draw_failed'; end if;
  update gx_people set giftee_id = null where id is not null;
  for i in 1 .. array_length(ids, 1) loop
    update gx_people set giftee_id = sh[i], seen = false where id = ids[i];
  end loop;
  return gx_admin(p_pass);
end $$;

create or replace function gx_admin_clear(p_pass text) returns json
language plpgsql security definer set search_path = public as $$
begin
  perform gx_check_admin(p_pass);
  update gx_people set giftee_id = null, seen = false where id is not null;
  return gx_admin(p_pass);
end $$;

create or replace function gx_admin_unlock(p_pass text) returns json
language plpgsql security definer set search_path = public as $$
begin
  perform gx_check_admin(p_pass);
  update gx_people set fails = 0 where id is not null;
  return gx_admin(p_pass);
end $$;

create or replace function gx_admin_set_pass(p_pass text, p_new text) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  perform gx_check_admin(p_pass);
  if length(coalesce(p_new, '')) < 4 then raise exception 'short_passcode'; end if;
  update gx_settings set admin_pass = p_new where id = 1;
  return true;
end $$;

-- Only the functions are open to the page
revoke execute on all functions in schema public from public;
revoke execute on function gx_check_admin(text), gx_norm(text) from anon, authenticated;
grant execute on function gx_names(), gx_reveal(text, text), gx_save_wishes(text, text, text, text, text),
  gx_admin(text), gx_admin_add(text, text[]), gx_admin_remove(text, text), gx_admin_draw(text),
  gx_admin_clear(text), gx_admin_unlock(text), gx_admin_set_pass(text, text) to anon, authenticated;
