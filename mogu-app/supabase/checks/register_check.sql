-- =====================================================================
-- お店の登録ができないときの確認（何も変えません）
--
--   Supabase の SQL Editor にまるごと貼って実行してください。
--   最後に表が出ます。「ちがいます」の行が原因です。
--
--   いちばん下の行では、最後にサインインした人として登録をためしに
--   1回だけ実行し、結果を見たら取り消します（お店は増えません）。
--   ※ 確認用の関数を1つ作り、使い終わったら消します
-- =====================================================================

create or replace function public.mogu_tmp_register_check()
returns table ("確認" text, "結果" text)
language plpgsql
as $$
declare
  v_uid uuid;
  v_who text;
  v_st uuid;
  v_fn oid;
  v_res text;
begin
  -- 1) 写真の置き場
  "確認" := '写真の置き場（shop-photos）があるか';
  "結果" := case when exists (select 1 from storage.buckets where id = 'shop-photos') then 'あっています' else 'ちがいます：ありません（20261118_round5_fix1.sql が流れていない）' end;
  return next;

  "確認" := '写真の置き場が JPEG を受け取るか';
  "結果" := coalesce((
    select case when allowed_mime_types is null or 'image/jpeg' = any(allowed_mime_types)
                then 'あっています' else 'ちがいます：' || array_to_string(allowed_mime_types, ',') end
      from storage.buckets where id = 'shop-photos'), '（置き場がないので見られません）');
  return next;

  "確認" := '写真を入れてよい決まり（insert）があるか';
  "結果" := case when exists (select 1 from pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname = 'mogu_shopphotos_insert_own')
                 then 'あっています' else 'ちがいます：決まりがありません（写真を入れられない）' end;
  return next;

  -- 2) 写真の決まりの中で使う関数を、アプリのログイン中の人が使えるか
  "確認" := 'mogu_is_guest をログイン中の人が使えるか';
  "結果" := case when to_regprocedure('public.mogu_is_guest(uuid)') is null then 'ちがいます：関数がありません'
                 when has_function_privilege('authenticated', 'public.mogu_is_guest(uuid)', 'execute') then 'あっています'
                 else 'ちがいます：使う権限がありません（写真を入れるところで止まる）' end;
  return next;

  "確認" := 'mogu_is_suspended をログイン中の人が使えるか';
  "結果" := case when to_regprocedure('public.mogu_is_suspended(uuid)') is null then 'ちがいます：関数がありません'
                 when has_function_privilege('authenticated', 'public.mogu_is_suspended(uuid)', 'execute') then 'あっています'
                 else 'ちがいます：使う権限がありません（写真を入れるところで止まる）' end;
  return next;

  -- 3) 登録の関数
  select p.oid into v_fn from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'register_shop' order by p.pronargs desc limit 1;
  "確認" := 'register_shop があり、アプリと同じ16個の引数か';
  "結果" := case when v_fn is null then 'ちがいます：関数がありません'
                 when (select pronargs from pg_proc where oid = v_fn) = 16 then 'あっています'
                 else 'ちがいます：引数が ' || (select pronargs from pg_proc where oid = v_fn) || ' 個' end;
  return next;

  "確認" := 'register_shop をログイン中の人が使えるか';
  "結果" := case when v_fn is null then '（関数がないので見られません）'
                 when has_function_privilege('authenticated', v_fn, 'execute') then 'あっています'
                 else 'ちがいます：使う権限がありません' end;
  return next;

  -- 4) 最後にサインインした人
  select u.id, coalesce(u.email, '(メールなし)') into v_uid, v_who
    from auth.users u
   order by coalesce((to_jsonb(u) ->> 'last_sign_in_at')::timestamptz, u.created_at) desc nulls last
   limit 1;
  "確認" := '最後にサインインした人';
  "結果" := coalesce(v_who, '(だれもいません)');
  return next;

  if v_uid is not null then
    "確認" := 'その人はゲストではないか';
    "結果" := case when to_regprocedure('public.mogu_is_guest(uuid)') is null then '（見られません）'
                   when public.mogu_is_guest(v_uid) then 'ちがいます：ゲストのままです（登録・写真は会員だけ）'
                   else 'あっています' end;
    return next;

    "確認" := 'その人は投稿を止められていないか';
    "結果" := case when to_regprocedure('public.mogu_is_suspended(uuid)') is null then '（見られません）'
                   when public.mogu_is_suspended(v_uid) then 'ちがいます：投稿が止められています'
                   else 'あっています' end;
    return next;
  end if;

  -- 5) ためしに1回登録して、取り消す
  "確認" := 'ためしに登録してみる（すぐ取り消します）';
  if v_uid is null or v_fn is null then
    "結果" := '（人か関数がないので、ためせません）';
    return next;
    return;
  end if;
  select id into v_st from public.stations where name = '渋谷' limit 1;
  if v_st is null then select id into v_st from public.stations limit 1; end if;
  if v_st is null then
    "結果" := 'ちがいます：駅が1つもありません（20261123_round5_stations_all.sql を流す）';
    return next;
    return;
  end if;

  perform set_config('request.jwt.claim.sub', v_uid::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', v_uid, 'role', 'authenticated')::text, true);
  begin
    perform public.register_shop(
      p_name => 'mogu確認用（取り消し）',
      p_station_id => v_st,
      p_walk_min => 5,
      p_genre_main => 'イタリアン',
      p_genre_sub => null,
      p_visited_on => (now() at time zone 'Asia/Tokyo')::date,
      p_time_of_day => 'dinner',
      p_budget_bucket => 3,
      p_gender => 'male',
      p_highlight_keys => array['taste'],
      p_highlight_reason => null,
      p_photos => jsonb_build_array(jsonb_build_object(
        'kind', 'food', 'path', v_uid || '/mogu-check.jpg', 'card_path', v_uid || '/mogu-check_c.jpg',
        'width', 1600, 'height', 1200)),
      p_fields => '{}'::jsonb,
      p_tags => array[]::text[],
      p_menu => '[]'::jsonb,
      p_comment => null);
    raise exception 'mogu_check_rollback';
  exception when others then
    if sqlerrm = 'mogu_check_rollback' then
      v_res := 'あっています（登録できます。ためした分は取り消しました）';
    else
      v_res := 'ちがいます：' || sqlerrm;
    end if;
  end;
  "結果" := v_res;
  return next;
end;
$$;

select * from public.mogu_tmp_register_check();

drop function if exists public.mogu_tmp_register_check();
