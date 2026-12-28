-- Travel Together: accounts, private trips, one-time invitations and Realtime.
-- Run inside a NEW dedicated Supabase project. All mutations use authenticated RPCs.
begin;
create table if not exists public.tt_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null check (char_length(display_name) between 1 and 60),
  updated_at timestamptz not null default now()
);
create table if not exists public.tt_trips (
  id text primary key check (id ~ '^[A-Za-z0-9_-]{1,80}$'),
  owner_id uuid not null references auth.users(id) on delete cascade,
  data jsonb not null,
  revision bigint not null default 1,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists public.tt_members (
  trip_id text not null references public.tt_trips(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null check (role in ('owner','partner')),
  joined_at timestamptz not null default now(),
  primary key (trip_id,user_id),
  unique (trip_id,role)
);
create index if not exists tt_members_user_idx on public.tt_members(user_id);
create table if not exists public.tt_invites (
  token text primary key,
  trip_id text not null references public.tt_trips(id) on delete cascade,
  created_by uuid not null references auth.users(id) on delete cascade,
  expires_at timestamptz not null,
  used_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);
create index if not exists tt_invites_trip_idx on public.tt_invites(trip_id);
alter table public.tt_profiles enable row level security;
alter table public.tt_trips enable row level security;
alter table public.tt_members enable row level security;
alter table public.tt_invites enable row level security;
revoke all on public.tt_profiles,public.tt_trips,public.tt_members,public.tt_invites from anon,authenticated;
grant select on public.tt_trips to authenticated;
create or replace function public.tt_is_member(p_trip_id text) returns boolean language sql stable security definer set search_path = '' as $$
 select auth.uid() is not null and exists(select 1 from public.tt_members m where m.trip_id=p_trip_id and m.user_id=auth.uid());
$$;
revoke all on function public.tt_is_member(text) from public,anon;
grant execute on function public.tt_is_member(text) to authenticated;
drop policy if exists tt_trip_member_read on public.tt_trips;
create policy tt_trip_member_read on public.tt_trips for select to authenticated using (public.tt_is_member(id));
-- Profiles and membership/invitation rows are available only through the RPCs below.
create or replace function public.tt_profile_get() returns text language plpgsql security definer set search_path = '' as $$
declare n text; u uuid:=auth.uid();
begin
 if u is null then raise exception 'Inicio de sesión necesario'; end if;
 select display_name into n from public.tt_profiles where user_id=u;
 if n is null then
   select left(trim(coalesce(raw_user_meta_data->>'display_name','')),60) into n from auth.users where id=u;
   if coalesce(n,'')='' then n:='Viajero'; end if;
   insert into public.tt_profiles(user_id,display_name) values(u,n) on conflict(user_id) do nothing;
   select display_name into n from public.tt_profiles where user_id=u;
 end if;
 return n;
end; $$;
create or replace function public.tt_profile_set(p_name text) returns text language plpgsql security definer set search_path = '' as $$
declare u uuid:=auth.uid(); n text:=left(trim(coalesce(p_name,'')),60);
begin
 if u is null then raise exception 'Inicio de sesión necesario'; end if;
 if n='' then raise exception 'El nombre no puede estar vacío'; end if;
 insert into public.tt_profiles(user_id,display_name) values(u,n) on conflict(user_id) do update set display_name=excluded.display_name,updated_at=now();
 return n;
end; $$;
-- Validate document shape and whitelist fields. Images may be compressed data URLs; limit the document size.
create or replace function public.tt_normalize_doc(p_data jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare d jsonb; k text; a jsonb; title text; dest text;
begin
 if p_data is null or jsonb_typeof(p_data)<>'object' or octet_length(p_data::text)>8388608 then raise exception 'Documento de viaje no válido o demasiado grande'; end if;
 title:=left(trim(coalesce(p_data->>'title','')),80); dest:=left(trim(coalesce(p_data->>'destination','')),100);
 if title='' or dest='' then raise exception 'Introduce un nombre y un destino'; end if;
 d:=jsonb_build_object('title',title,'destination',dest,'start',coalesce(p_data->'start','""'::jsonb),'end',coalesce(p_data->'end','""'::jsonb),'cover',coalesce(p_data->'cover','""'::jsonb),'coverMeta',coalesce(p_data->'coverMeta','null'::jsonb),'limit',coalesce(p_data->'limit','0'::jsonb));
 foreach k in array array['places','transport','lodging','itinerary','budget','comments','activity'] loop
  a:=coalesce(p_data->k,'[]'::jsonb);
  if jsonb_typeof(a)<>'array' then raise exception 'Colección no válida: %',k; end if;
  if jsonb_array_length(a)>1000 or exists(select 1 from jsonb_array_elements(a) x where jsonb_typeof(x)<>'object' or coalesce(x->>'id','') !~ '^[A-Za-z0-9_-]{1,80}$') then raise exception 'Elementos no válidos: %',k; end if;
  if (select count(*) from jsonb_array_elements(a))<>(select count(distinct x->>'id') from jsonb_array_elements(a) x) then raise exception 'Elementos duplicados: %',k; end if;
  d:=jsonb_set(d,array[k],a,true);
 end loop;
 return d;
end; $$;
-- A participant cannot change the other participant's votes, even by sending custom API requests.
create or replace function public.tt_preserve_votes(p_new jsonb,p_old jsonb,p_slot text) returns jsonb language plpgsql set search_path = '' as $$
declare d jsonb:=p_new; k text; other_slot text:=case when p_slot='me' then 'partner' else 'me' end; item jsonb; old_item jsonb; votes jsonb; result jsonb; own jsonb; other_vote jsonb;
begin
 foreach k in array array['places','lodging'] loop
  result:='[]'::jsonb;
  for item in select value from jsonb_array_elements(coalesce(d->k,'[]'::jsonb)) loop
   old_item:=null; select value into old_item from jsonb_array_elements(coalesce(p_old->k,'[]'::jsonb)) where value->>'id'=item->>'id' limit 1;
   votes:='{}'::jsonb; own:=item->'votes'->p_slot; other_vote:=old_item->'votes'->other_slot;
   if (k='places' and own in ('"yes"'::jsonb,'"no"'::jsonb)) or (k='lodging' and own='true'::jsonb) then votes:=jsonb_set(votes,array[p_slot],own,true); end if;
   if other_vote is not null and other_vote<>'null'::jsonb then votes:=jsonb_set(votes,array[other_slot],other_vote,true);end if;
   result:=result||jsonb_build_array(jsonb_set(item,'{votes}',votes,true));
  end loop;
  d:=jsonb_set(d,array[k],result,true);
 end loop;
 return d;
end; $$;
-- Stamp actual account names on new comments and activity; preserve original authors of existing entries.
create or replace function public.tt_stamp_authorship(p_new jsonb,p_old jsonb,p_uid uuid,p_name text) returns jsonb language plpgsql set search_path = '' as $$
declare d jsonb:=p_new; k text; item jsonb; old_item jsonb; result jsonb;
begin
 foreach k in array array['comments','activity'] loop
  result:='[]'::jsonb;
  for item in select value from jsonb_array_elements(coalesce(d->k,'[]'::jsonb)) loop
   old_item:=null;select value into old_item from jsonb_array_elements(coalesce(p_old->k,'[]'::jsonb)) where value->>'id'=item->>'id' limit 1;
   if old_item is null then
    item:=item||jsonb_build_object('authorId',p_uid::text,'by',p_name,'at',case when jsonb_typeof(item->'at')='string' and item->>'at' ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T' then item->'at' else to_jsonb(now()) end);
   else
    item:=item||jsonb_build_object('authorId',coalesce(old_item->'authorId','null'::jsonb),'by',coalesce(old_item->'by','"Cuenta"'::jsonb),'at',coalesce(old_item->'at',to_jsonb(now())));
   end if;
   result:=result||jsonb_build_array(item);
  end loop;
  d:=jsonb_set(d,array[k],result,true);
 end loop;
 return d;
end; $$;
create or replace function public.tt_list_trips() returns table(trip_id text,data jsonb,revision bigint,owner_id uuid,member_role text,owner_name text,partner_name text) language sql stable security definer set search_path = '' as $$
 select t.id,t.data,t.revision,t.owner_id,m.role,coalesce(po.display_name,'Organizador'),case when mp.user_id is not null then coalesce(pp.display_name,'Compañero') else null end
 from public.tt_trips t join public.tt_members m on m.trip_id=t.id and m.user_id=auth.uid()
 left join public.tt_profiles po on po.user_id=t.owner_id
 left join public.tt_members mp on mp.trip_id=t.id and mp.role='partner'
 left join public.tt_profiles pp on pp.user_id=mp.user_id
 where auth.uid() is not null order by t.created_at;
$$;
create or replace function public.tt_create_trip(p_id text,p_data jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare u uuid:=auth.uid(); d jsonb; existing public.tt_trips%rowtype;
begin
 if u is null then raise exception 'Inicio de sesión necesario'; end if;
 if p_id is null or p_id !~ '^[A-Za-z0-9_-]{1,80}$' then raise exception 'Identificador no válido';end if;
 select * into existing from public.tt_trips where id=p_id;
 if found then
  if existing.owner_id<>u then raise exception 'Identificador no disponible'; end if;
  return jsonb_build_object('ok',true,'created',false,'data',existing.data,'revision',existing.revision);
 end if;
 d:=public.tt_preserve_votes(public.tt_normalize_doc(p_data),'{}'::jsonb,'me');
 d:=public.tt_stamp_authorship(d,'{}'::jsonb,u,public.tt_profile_get());
 insert into public.tt_trips(id,owner_id,data) values(p_id,u,d);
 insert into public.tt_members(trip_id,user_id,role) values(p_id,u,'owner');
 return jsonb_build_object('ok',true,'created',true,'data',d,'revision',1);
end; $$;
-- Compare-and-swap revision: the client merges nonconflicting local and remote edits on conflict.
create or replace function public.tt_save_trip(p_id text,p_revision bigint,p_data jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare u uuid:=auth.uid(); mrole text; old public.tt_trips%rowtype; d jsonb; rev bigint;
begin
 if u is null then raise exception 'Inicio de sesión necesario';end if;
 select role into mrole from public.tt_members where trip_id=p_id and user_id=u;
 if mrole is null then raise exception 'No tienes acceso al viaje';end if;
 select * into old from public.tt_trips where id=p_id for update;
 if not found then raise exception 'Viaje no encontrado';end if;
 if not exists(select 1 from public.tt_members where trip_id=p_id and user_id=u) then raise exception 'No tienes acceso al viaje';end if;
 if old.revision<>p_revision then return jsonb_build_object('ok',false,'data',old.data,'revision',old.revision);end if;
 d:=public.tt_preserve_votes(public.tt_normalize_doc(p_data),old.data,case when mrole='owner' then 'me' else 'partner' end);
 d:=public.tt_stamp_authorship(d,old.data,u,public.tt_profile_get());
 if d=old.data then return jsonb_build_object('ok',true,'data',old.data,'revision',old.revision);end if;
 update public.tt_trips set data=d,revision=revision+1,updated_at=now() where id=p_id returning revision into rev;
 return jsonb_build_object('ok',true,'data',d,'revision',rev);
end; $$;
create or replace function public.tt_remove_trip(p_id text) returns boolean language plpgsql security definer set search_path = '' as $$
declare u uuid:=auth.uid(); r text;
begin
 if u is null then raise exception 'Inicio de sesión necesario';end if;
 select role into r from public.tt_members where trip_id=p_id and user_id=u;
 if r is null then return true;end if;
 if r='owner' then delete from public.tt_trips where id=p_id and owner_id=u;
 else delete from public.tt_members where trip_id=p_id and user_id=u; update public.tt_trips set data=public.tt_preserve_votes(data,'{}'::jsonb,'me'),revision=revision+1,updated_at=now() where id=p_id; end if;
 return true;
end; $$;
create or replace function public.tt_create_invite(p_id text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare u uuid:=auth.uid(); tok text; exp timestamptz:=now()+interval '7 days';
begin
 if u is null or not exists(select 1 from public.tt_members where trip_id=p_id and user_id=u and role='owner') then raise exception 'Solo el organizador puede invitar';end if;
 perform 1 from public.tt_trips where id=p_id for update;
 if exists(select 1 from public.tt_members where trip_id=p_id and role='partner') then raise exception 'Este viaje ya tiene un compañero';end if;
 delete from public.tt_invites where trip_id=p_id and used_by is null;
 tok:=gen_random_uuid()::text||gen_random_uuid()::text;
 insert into public.tt_invites(token,trip_id,created_by,expires_at) values(tok,p_id,u,exp);
 return jsonb_build_object('token',tok,'expires_at',exp);
end; $$;
create or replace function public.tt_accept_invite(p_token text) returns text language plpgsql security definer set search_path = '' as $$
declare u uuid:=auth.uid(); inv public.tt_invites%rowtype;
begin
 if u is null then raise exception 'Inicio de sesión necesario';end if;
 if p_token is null or length(p_token)>100 then raise exception 'Invitación no válida';end if;
 select * into inv from public.tt_invites where token=p_token;
 if not found then raise exception 'La invitación no existe o ha caducado';end if;
 perform 1 from public.tt_trips where id=inv.trip_id for update;
 select * into inv from public.tt_invites where token=p_token for update;
 if not found then raise exception 'La invitación no existe o ha caducado';end if;
 if exists(select 1 from public.tt_members where trip_id=inv.trip_id and user_id=u) then return inv.trip_id;end if;
 if inv.expires_at<now() or inv.used_by is not null then raise exception 'La invitación no existe o ha caducado';end if;
 if exists(select 1 from public.tt_members where trip_id=inv.trip_id and role='partner') then raise exception 'Este viaje ya tiene un compañero';end if;
 perform public.tt_profile_get();
 insert into public.tt_members(trip_id,user_id,role) values(inv.trip_id,u,'partner');
 update public.tt_invites set used_by=u where token=p_token;
 update public.tt_trips set revision=revision+1,updated_at=now() where id=inv.trip_id;
 return inv.trip_id;
end; $$;
-- No direct execution of internal helpers. Public RPCs require an authenticated JWT.
revoke all on function public.tt_normalize_doc(jsonb),public.tt_preserve_votes(jsonb,jsonb,text),public.tt_stamp_authorship(jsonb,jsonb,uuid,text) from public,anon,authenticated;
revoke all on function public.tt_profile_get(),public.tt_profile_set(text),public.tt_list_trips(),public.tt_create_trip(text,jsonb),public.tt_save_trip(text,bigint,jsonb),public.tt_remove_trip(text),public.tt_create_invite(text),public.tt_accept_invite(text) from public,anon;
grant execute on function public.tt_profile_get(),public.tt_profile_set(text),public.tt_list_trips(),public.tt_create_trip(text,jsonb),public.tt_save_trip(text,bigint,jsonb),public.tt_remove_trip(text),public.tt_create_invite(text),public.tt_accept_invite(text) to authenticated;
alter table public.tt_trips replica identity full;
do $$ begin
 if exists(select 1 from pg_publication where pubname='supabase_realtime') and not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='tt_trips') then
  alter publication supabase_realtime add table public.tt_trips;
 end if;
end $$;
commit;
