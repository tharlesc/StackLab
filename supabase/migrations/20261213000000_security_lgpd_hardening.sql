-- =============================================================================
-- StackLab — Hardening de segurança e LGPD (Art. 6º VII/X, Art. 46 da Lei 13.709/2018)
-- -----------------------------------------------------------------------------
-- Cole no SQL Editor do Supabase e execute. Idempotente.
--
-- Brechas corrigidas:
--   1. [CRÍTICO] create_client_user / reset_client_password eram SECURITY DEFINER,
--      liberadas para `anon` e sem checagem de papel. Qualquer pessoa com a anon key
--      (embutida no app) podia criar um usuário MASTER ou trocar a senha de qualquer
--      conta (inclusive de masters) -> tomada total do sistema.
--      Agora: só master ativo executa; `anon` perde o EXECUTE; não sobrescreve conta
--      existente; não altera senha de master; senha temporária gerada no servidor.
--   2. [ALTO] Senha temporária gravada em texto puro em profiles.temp_password e
--      legível por outros usuários (profiles_select expõe linhas de masters a todos).
--      Agora: coluna zerada e trigger impede qualquer gravação. A senha só aparece
--      uma vez, na resposta da RPC, para o master que a gerou.
--   3. [ALTO] Usuários "cliente" eram gravados com role 'operador' e, por isso, podiam
--      criar/editar RDOs da obra pela API. Agora recebem role 'client' (somente
--      leitura de RDOs aprovados) e is_obra_operador exige role 'operador'.
--   4. [MÉDIO] Leitura de RDO aprovado pelo cliente não verificava `ativo`:
--      cliente desativado continuava lendo com o token ainda válido.
--   5. [MÉDIO] Sem trilha de auditoria de ações administrativas (criação de usuário,
--      reset de senha, mudança de papel/ativação, aprovação/rejeição de RDO).
--      Agora: security_audit_log append-only com encadeamento de hash.
--
-- Gargalo corrigido:
--   6. Policies chamavam is_master()/auth.uid() POR LINHA. Envolvê-las em
--      (select ...) faz o Postgres avaliar uma vez por consulta (initPlan),
--      recomendação oficial do Supabase para RLS em tabelas grandes.
-- =============================================================================


-- =============================================================================
-- 0. Papel 'client' correto para usuários já existentes
-- -----------------------------------------------------------------------------
-- O app identificava clientes pelo cargo ("Cliente / Fiscal") porque o RPC antigo
-- gravava role = 'operador'. Corrige o papel no banco para que o RLS os trate como
-- somente leitura. Revise o resultado se algum operador real tiver "cliente" no cargo.
-- =============================================================================
update public.profiles
   set role = 'client'
 where role = 'operador'
   and cargo ilike '%cliente%';


-- =============================================================================
-- 1. Funções de autorização
-- =============================================================================

-- Usuário logado está ativo? (token ainda válido de conta desativada não passa)
create or replace function public.is_active_user()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.profiles where id = auth.uid() and ativo);
$$;

-- Escrita: só operador ativo atribuído à obra (cliente NÃO passa).
create or replace function public.is_obra_operador(p_obra_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.obra_operadores oo
    join public.profiles p on p.id = oo.operador_id
    where oo.obra_id = p_obra_id
      and oo.operador_id = auth.uid()
      and p.ativo
      and p.role = 'operador'
  );
$$;

-- Leitura: qualquer membro ativo vinculado à obra (operador ou cliente).
create or replace function public.is_obra_membro(p_obra_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.obra_operadores oo
    join public.profiles p on p.id = oo.operador_id
    where oo.obra_id = p_obra_id
      and oo.operador_id = auth.uid()
      and p.ativo
  );
$$;

create or replace function public.can_read_rdo(p_rdo_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select public.is_master()
      or exists (
        select 1 from public.rdos r
        where r.id = p_rdo_id
          and (
            (r.operador_id = auth.uid() and public.is_active_user())
            or (r.status = 'aprovado' and public.is_obra_membro(r.obra_id))
          )
      );
$$;

-- Escrita de dados de RDO continua exigindo is_obra_operador (agora sem clientes).
create or replace function public.can_edit_rdo(p_rdo_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select public.is_master()
      or exists (
        select 1 from public.rdos r
        where r.id = p_rdo_id
          and r.operador_id = auth.uid()
          and (
            r.status in ('rascunho', 'rejeitado')
            or (r.status = 'pendente_aprovacao' and r.enviado_em >= now() - interval '10 minutes')
          )
          and public.is_obra_operador(r.obra_id)
      );
$$;


-- =============================================================================
-- 2. Policies reescritas (segurança + desempenho com initPlan)
-- =============================================================================

-- ---------- profiles ----------
drop policy if exists profiles_select on public.profiles;
create policy profiles_select on public.profiles
  for select to authenticated
  using (
    id = (select auth.uid())
    or (select public.is_master())
    or role = 'master'          -- nome de quem aprovou/rejeitou o RDO
  );

drop policy if exists profiles_update on public.profiles;
create policy profiles_update on public.profiles
  for update to authenticated
  using (id = (select auth.uid()) or (select public.is_master()))
  with check (id = (select auth.uid()) or (select public.is_master()));

-- ---------- obras ----------
drop policy if exists obras_select on public.obras;
create policy obras_select on public.obras
  for select to authenticated
  using ((select public.is_master()) or public.is_obra_membro(id));

drop policy if exists obras_master_all on public.obras;
create policy obras_master_all on public.obras
  for all to authenticated
  using ((select public.is_master()))
  with check ((select public.is_master()));

-- ---------- obra_operadores ----------
drop policy if exists obra_operadores_select on public.obra_operadores;
create policy obra_operadores_select on public.obra_operadores
  for select to authenticated
  using ((select public.is_master()) or operador_id = (select auth.uid()));

drop policy if exists obra_operadores_master_all on public.obra_operadores;
create policy obra_operadores_master_all on public.obra_operadores
  for all to authenticated
  using ((select public.is_master()))
  with check ((select public.is_master()));

-- ---------- rdos ----------
drop policy if exists rdos_select on public.rdos;
create policy rdos_select on public.rdos
  for select to authenticated
  using (
    (select public.is_master())
    or (operador_id = (select auth.uid()) and (select public.is_active_user()))
    or (status = 'aprovado' and public.is_obra_membro(obra_id))
  );

drop policy if exists rdos_insert on public.rdos;
create policy rdos_insert on public.rdos
  for insert to authenticated
  with check (
    (select public.is_master())
    or (
      operador_id = (select auth.uid())
      and public.is_obra_operador(obra_id)
      and exists (select 1 from public.obras o where o.id = rdos.obra_id and o.ativa)
    )
  );

drop policy if exists rdos_update on public.rdos;
create policy rdos_update on public.rdos
  for update to authenticated
  using (
    (select public.is_master())
    or (operador_id = (select auth.uid()) and status in ('rascunho', 'rejeitado') and public.is_obra_operador(obra_id))
  )
  with check (
    (select public.is_master())
    or (operador_id = (select auth.uid()) and status in ('rascunho', 'pendente_aprovacao', 'rejeitado'))
  );

drop policy if exists rdos_delete on public.rdos;
create policy rdos_delete on public.rdos
  for delete to authenticated
  using (
    (select public.is_master())
    or (operador_id = (select auth.uid()) and status = 'rascunho')
  );

-- ---------- tabelas filhas: master resolvido uma vez por consulta ----------
do $$
declare
  t text;
begin
  foreach t in array array['rdo_clima','rdo_efetivo','rdo_maquinas','rdo_atividades','rdo_insumos','rdo_fatos','rdo_fotos']
  loop
    execute format('drop policy if exists %I on public.%I', t || '_select', t);
    execute format(
      'create policy %I on public.%I for select to authenticated using ((select public.is_master()) or public.can_read_rdo(rdo_id))',
      t || '_select', t);

    execute format('drop policy if exists %I on public.%I', t || '_insert', t);
    execute format(
      'create policy %I on public.%I for insert to authenticated with check ((select public.is_master()) or public.can_edit_rdo(rdo_id))',
      t || '_insert', t);

    execute format('drop policy if exists %I on public.%I', t || '_update', t);
    execute format(
      'create policy %I on public.%I for update to authenticated using ((select public.is_master()) or public.can_edit_rdo(rdo_id)) with check ((select public.is_master()) or public.can_edit_rdo(rdo_id))',
      t || '_update', t);

    execute format('drop policy if exists %I on public.%I', t || '_delete', t);
    execute format(
      'create policy %I on public.%I for delete to authenticated using ((select public.is_master()) or public.can_edit_rdo(rdo_id))',
      t || '_delete', t);
  end loop;
end $$;


-- =============================================================================
-- 3. Senha temporária nunca persistida em texto puro
-- =============================================================================
update public.profiles set temp_password = null where temp_password is not null;

create or replace function public.strip_temp_password()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.temp_password := null;
  return new;
end;
$$;

drop trigger if exists profiles_strip_temp_password on public.profiles;
create trigger profiles_strip_temp_password
  before insert or update on public.profiles
  for each row execute function public.strip_temp_password();

comment on column public.profiles.temp_password is
  'DESCONTINUADA (LGPD Art. 46): sempre NULL. Mantida só para compatibilidade com versões antigas do app.';


-- =============================================================================
-- 4. Trilha de auditoria append-only com encadeamento de hash
-- -----------------------------------------------------------------------------
-- Sem PII em claro: guarda apenas IDs e metadados mínimos. actor_id/target_id NÃO
-- têm FK, para o registro sobreviver à exclusão do titular (prestação de contas).
-- Retenção sugerida: 5 anos (ver .lgpd/retention.md).
-- =============================================================================
create table if not exists public.security_audit_log (
  seq          bigint generated always as identity primary key,
  occurred_at  timestamptz not null default now(),
  actor_id     uuid,
  action       text not null,
  target_type  text not null,
  target_id    uuid,
  metadata     jsonb not null default '{}'::jsonb,
  prev_hash    text,
  hash         text not null
);

create index if not exists security_audit_log_target_idx on public.security_audit_log (target_type, target_id);
create index if not exists security_audit_log_occurred_idx on public.security_audit_log (occurred_at desc);

alter table public.security_audit_log enable row level security;

drop policy if exists security_audit_log_select on public.security_audit_log;
create policy security_audit_log_select on public.security_audit_log
  for select to authenticated
  using ((select public.is_master()));
-- Sem policies de INSERT/UPDATE/DELETE: só funções SECURITY DEFINER gravam.

revoke insert, update, delete, truncate on public.security_audit_log from anon, authenticated;

-- Calcula o hash encadeado de forma serializada (sem bifurcação em inserts paralelos).
create or replace function public.security_audit_log_chain()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_prev text;
begin
  perform pg_advisory_xact_lock(hashtextextended('security_audit_log', 0));
  select l.hash into v_prev from public.security_audit_log l order by l.seq desc limit 1;
  new.occurred_at := now();
  new.prev_hash := v_prev;
  new.hash := encode(
    extensions.digest(
      coalesce(v_prev, '') || '|' || new.occurred_at::text || '|' || coalesce(new.actor_id::text, '') || '|' ||
      new.action || '|' || new.target_type || '|' || coalesce(new.target_id::text, '') || '|' || new.metadata::text,
      'sha256'
    ),
    'hex'
  );
  return new;
end;
$$;

drop trigger if exists security_audit_log_chain_trg on public.security_audit_log;
create trigger security_audit_log_chain_trg
  before insert on public.security_audit_log
  for each row execute function public.security_audit_log_chain();

create or replace function public.security_audit_log_immutable()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  raise exception 'security_audit_log é append-only.' using errcode = '42501';
end;
$$;

drop trigger if exists security_audit_log_no_update on public.security_audit_log;
create trigger security_audit_log_no_update
  before update or delete on public.security_audit_log
  for each row execute function public.security_audit_log_immutable();

drop trigger if exists security_audit_log_no_truncate on public.security_audit_log;
create trigger security_audit_log_no_truncate
  before truncate on public.security_audit_log
  for each statement execute function public.security_audit_log_immutable();

create or replace function public.log_security_event(
  p_action text,
  p_target_type text,
  p_target_id uuid,
  p_metadata jsonb default '{}'::jsonb
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.security_audit_log (actor_id, action, target_type, target_id, metadata)
  values (auth.uid(), p_action, p_target_type, p_target_id, coalesce(p_metadata, '{}'::jsonb));
end;
$$;

revoke execute on function public.log_security_event(text, text, uuid, jsonb) from public, anon, authenticated;

-- Mudança de papel / ativação / exclusão de perfil
create or replace function public.audit_profiles_changes()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' then
    if new.role is distinct from old.role then
      perform public.log_security_event('PROFILE_ROLE_CHANGED', 'profile', new.id,
        jsonb_build_object('from', old.role, 'to', new.role));
    end if;
    if new.ativo is distinct from old.ativo then
      perform public.log_security_event(
        case when new.ativo then 'PROFILE_ACTIVATED' else 'PROFILE_DEACTIVATED' end,
        'profile', new.id, '{}'::jsonb);
    end if;
    return new;
  elsif tg_op = 'DELETE' then
    perform public.log_security_event('PROFILE_DELETED', 'profile', old.id,
      jsonb_build_object('role', old.role));
    return old;
  end if;
  return null;
end;
$$;

drop trigger if exists profiles_audit_trg on public.profiles;
create trigger profiles_audit_trg
  after update or delete on public.profiles
  for each row execute function public.audit_profiles_changes();

-- Aprovação / rejeição / envio de RDO
create or replace function public.audit_rdo_status()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.status is distinct from old.status then
    perform public.log_security_event('RDO_STATUS_CHANGED', 'rdo', new.id,
      jsonb_build_object('from', old.status, 'to', new.status));
  end if;
  return new;
end;
$$;

drop trigger if exists rdos_audit_status_trg on public.rdos;
create trigger rdos_audit_status_trg
  after update of status on public.rdos
  for each row execute function public.audit_rdo_status();


-- =============================================================================
-- 5. RPCs administrativas seguras
-- =============================================================================

-- As versões antigas aceitavam a senha do chamador e eram liberadas para anon.
drop function if exists public.create_client_user(text, text, text, text, text, text);
drop function if exists public.reset_client_password(uuid, text);

-- Senha temporária forte (12 caracteres, alfabeto sem ambiguidades), gerada no banco.
create or replace function public.generate_temp_password()
returns text
language plpgsql
volatile
set search_path = ''
as $$
declare
  v_alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789';
  v_bytes bytea := extensions.gen_random_bytes(12);
  v_out text := '';
  i int;
begin
  for i in 0..11 loop
    v_out := v_out || substr(v_alphabet, (get_byte(v_bytes, i) % length(v_alphabet)) + 1, 1);
  end loop;
  return v_out;
end;
$$;

revoke execute on function public.generate_temp_password() from public, anon, authenticated;

create or replace function public.create_client_user(
  p_email text,
  p_name text,
  p_role text default 'client',
  p_cargo text default 'Cliente / Fiscal',
  p_obra_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id     uuid := gen_random_uuid();
  v_clean_email text := lower(trim(coalesce(p_email, '')));
  v_name        text := trim(coalesce(p_name, ''));
  v_role        public.user_role;
  v_password    text;
begin
  if not public.is_master() then
    raise exception 'Apenas usuários master ativos podem cadastrar usuários.' using errcode = '42501';
  end if;

  if v_clean_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    raise exception 'E-mail inválido.' using errcode = '22023';
  end if;
  if length(v_name) = 0 or length(v_name) > 120 then
    raise exception 'Nome inválido.' using errcode = '22023';
  end if;

  v_role := case lower(coalesce(p_role, 'client'))
              when 'master' then 'master'::public.user_role
              when 'client' then 'client'::public.user_role
              else 'operador'::public.user_role
            end;

  -- Nunca sobrescreve conta existente (o RPC antigo trocava a senha de qualquer e-mail).
  if exists (select 1 from auth.users u where lower(u.email) = v_clean_email) then
    raise exception 'Já existe um usuário com este e-mail. Use a redefinição de senha.' using errcode = '23505';
  end if;

  if p_obra_id is not null and not exists (select 1 from public.obras o where o.id = p_obra_id) then
    raise exception 'Obra não encontrada.' using errcode = '22023';
  end if;

  v_password := public.generate_temp_password();

  insert into auth.users (
    instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
    confirmation_token, recovery_token, email_change_token_new, email_change,
    email_change_token_current, phone_change, phone_change_token, reauthentication_token
  ) values (
    '00000000-0000-0000-0000-000000000000', v_user_id, 'authenticated', 'authenticated',
    v_clean_email, extensions.crypt(v_password, extensions.gen_salt('bf')), now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    jsonb_build_object('name', v_name, 'cargo', p_cargo),
    now(), now(), '', '', '', '', '', '', '', ''
  );

  insert into auth.identities (id, user_id, identity_data, provider, provider_id, last_sign_in_at, created_at, updated_at)
  values (
    v_user_id, v_user_id,
    jsonb_build_object('sub', v_user_id::text, 'email', v_clean_email),
    'email', v_user_id::text, null, now(), now()
  );

  -- handle_new_user já criou o profile como 'operador'; ajusta papel e dados.
  -- auth.uid() é o master, então protect_profile_fields permite a mudança de role.
  update public.profiles
     set nome = v_name,
         cargo = p_cargo,
         role = v_role,
         ativo = true,
         is_first_access = true
   where id = v_user_id;

  if p_obra_id is not null and v_role <> 'master' then
    insert into public.obra_operadores (obra_id, operador_id)
    values (p_obra_id, v_user_id)
    on conflict do nothing;
  end if;

  perform public.log_security_event('USER_CREATED', 'profile', v_user_id,
    jsonb_build_object('role', v_role, 'obra_id', p_obra_id));

  return jsonb_build_object(
    'id', v_user_id,
    'email', v_clean_email,
    'name', v_name,
    'role', p_cargo,
    'profile', case v_role when 'master' then 'master' when 'client' then 'client' else 'common' end,
    'tempPassword', v_password,   -- exibida uma única vez ao master; nunca gravada em claro
    'isFirstAccess', true
  );
end;
$$;

create or replace function public.reset_client_password(p_user_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_password text;
  v_role     public.user_role;
begin
  if not public.is_master() then
    raise exception 'Apenas usuários master ativos podem redefinir senhas.' using errcode = '42501';
  end if;

  select role into v_role from public.profiles where id = p_user_id;
  if v_role is null then
    raise exception 'Usuário não encontrado.' using errcode = '22023';
  end if;
  if v_role = 'master' then
    raise exception 'A senha de um master não pode ser redefinida por esta função.' using errcode = '42501';
  end if;

  v_password := public.generate_temp_password();

  update auth.users
     set encrypted_password = extensions.crypt(v_password, extensions.gen_salt('bf')),
         updated_at = now()
   where id = p_user_id;

  update public.profiles
     set is_first_access = true
   where id = p_user_id;

  perform public.log_security_event('PASSWORD_RESET', 'profile', p_user_id, '{}'::jsonb);

  return v_password;
end;
$$;

-- Supabase concede EXECUTE a anon por padrão em funções novas: remove explicitamente.
revoke execute on function public.create_client_user(text, text, text, text, uuid) from public, anon;
revoke execute on function public.reset_client_password(uuid) from public, anon;
grant execute on function public.create_client_user(text, text, text, text, uuid) to authenticated, service_role;
grant execute on function public.reset_client_password(uuid) to authenticated, service_role;


-- =============================================================================
-- PÓS-INSTALAÇÃO (painel do Supabase — não é possível via SQL)
-- -----------------------------------------------------------------------------
-- * Authentication > Sign In / Providers: desative "Allow new users to sign up".
--   O app só cria contas pela RPC acima; com o cadastro aberto, qualquer pessoa
--   com a anon key cria um perfil 'operador' e lê nome/e-mail dos masters.
-- * Authentication > Policies: senha mínima de 8+ caracteres.
-- =============================================================================
