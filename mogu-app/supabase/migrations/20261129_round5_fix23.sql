-- =====================================================================
-- 第5回 直し23：お店を登録すると最後で失敗する（place_id が空）
--
--   登録したお店（shops）は、ホーム・保存・グループで使えるように
--   restaurants 表にも自動で写している（20261118_round5_fix7.sql）。
--   ところが restaurants は Google 時代の作りのままで、
--     place_id（Google のお店の番号）が「空ではいけない」
--   になっていた。手で登録したお店には Google の番号がないので、
--   写すところで
--     null value in column "place_id" of relation "restaurants"
--     violates not-null constraint
--   となり、登録ぜんたいが取り消されていた（アプリでは「通信できません」）。
--
--   Google はもう使わないので、Google 時代の列は「空でもよい」にする。
--   ・place_id のほか、写すときに入れない列で「空ではいけない・決まった値もない」ものも同じにする
--     （place_id を直しても、次の列で同じように止まらないように）
--   ・写すときに入れる列でも、中身が空になりうるもの（予算・写真など）は同じにする
--   ・いま入っているお店の中身は何も変えない
--
--   最後に、ためしに1回登録して取り消し、通るかどうかを表で出します。
--   20261123_round5_fix22.sql のあとに、1回だけ実行してください
-- =====================================================================

do $$
declare
  c record;
  -- 写すときに入れるが、空になりうる列（駅の場所・予算・写真など）
  v_maybe_empty text[] := array['lat','lng','area','station','walk_minutes','price_level','photos','photo_food'];
  -- 写すときにかならず中身が入る列（ここは変えない）
  v_always text[] := array['id','name','genre','is_excluded','updated_at'];
begin
  for c in
    select column_name, column_default
      from information_schema.columns
     where table_schema = 'public' and table_name = 'restaurants' and is_nullable = 'NO'
  loop
    if c.column_name = any(v_always) then
      continue;
    end if;
    if c.column_name = any(v_maybe_empty) or c.column_default is null then
      execute format('alter table public.restaurants alter column %I drop not null', c.column_name);
      raise notice '空でもよいにした列: %', c.column_name;
    end if;
  end loop;
end $$;

-- これまで写せなかったお店があれば、写し直す
update public.shops s set name = s.name
 where s.status <> 'deleted'
   and not exists (select 1 from public.restaurants r where r.id = s.id);

-- ---------------------------------------------------------------------
-- 確認：ためしに1回登録して取り消す（お店は増えません）
-- ---------------------------------------------------------------------
create or replace function public.mogu_tmp_fix23_check()
returns table ("確認" text, "結果" text)
language plpgsql
as $$
declare
  v_uid uuid;
  v_st uuid;
  v_res text;
begin
  "確認" := 'restaurants でまだ「空ではいけない」列';
  "結果" := coalesce((
    select string_agg(column_name, ', ' order by ordinal_position)
      from information_schema.columns
     where table_schema = 'public' and table_name = 'restaurants' and is_nullable = 'NO'), '(なし)');
  return next;

  select u.id into v_uid from auth.users u
   order by coalesce((to_jsonb(u) ->> 'last_sign_in_at')::timestamptz, u.created_at) desc nulls last limit 1;
  select id into v_st from public.stations where name = '渋谷' limit 1;
  if v_st is null then select id into v_st from public.stations limit 1; end if;

  "確認" := 'ためしに登録してみる（すぐ取り消します）';
  if v_uid is null or v_st is null then
    "結果" := '（人か駅がないので、ためせません）';
    return next;
    return;
  end if;
  perform set_config('request.jwt.claim.sub', v_uid::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', v_uid, 'role', 'authenticated')::text, true);
  begin
    perform public.register_shop(
      p_name => 'mogu確認用（取り消し）', p_station_id => v_st, p_walk_min => 5,
      p_genre_main => 'イタリアン', p_genre_sub => null,
      p_visited_on => (now() at time zone 'Asia/Tokyo')::date, p_time_of_day => 'dinner',
      p_budget_bucket => 3, p_gender => 'male',
      p_highlight_keys => array['taste'], p_highlight_reason => null,
      p_photos => jsonb_build_array(jsonb_build_object(
        'kind', 'food', 'path', v_uid || '/mogu-check.jpg', 'card_path', v_uid || '/mogu-check_c.jpg',
        'width', 1600, 'height', 1200)),
      p_fields => '{}'::jsonb, p_tags => array[]::text[], p_menu => '[]'::jsonb, p_comment => null);
    raise exception 'mogu_check_rollback';
  exception when others then
    v_res := case when sqlerrm = 'mogu_check_rollback'
                  then 'あっています（登録できます。ためした分は取り消しました）'
                  else 'ちがいます：' || sqlerrm end;
  end;
  "結果" := v_res;
  return next;
end;
$$;

select * from public.mogu_tmp_fix23_check();

drop function if exists public.mogu_tmp_fix23_check();
