-- =============================================================================
-- StackLab — Bucket rdo-fotos PRIVADO (LGPD Art. 46; Art. 6º, III e VII)
-- -----------------------------------------------------------------------------
-- Antes: bucket público. Qualquer URL vazada (PDF encaminhado, print, log) dava
-- acesso permanente a fotos com geolocalização, sem autenticação nem RLS.
-- Agora: leitura só por URL assinada de curta duração (1h), emitida pelo Storage
-- após a policy rdo_fotos_storage_select (can_read_rdo) aprovar o usuário logado.
--
-- Pré-requisito: versão do app que usa createSignedUrls (rdoPhotoUtils.signRdoPhotoPaths).
-- Versões antigas do app passam a mostrar "Foto indisponível" para fotos remotas.
-- Execute depois de 20261213000000_security_lgpd_hardening.sql.
-- =============================================================================

update storage.buckets
   set public = false
 where id = 'rdo-fotos';

-- URLs públicas gravadas deixam de funcionar e não devem circular: o app resolve
-- tudo a partir de storage_path.
update public.rdo_fotos set url = null where url is not null;

comment on column public.rdo_fotos.url is
  'DESCONTINUADA: sempre NULL. Bucket privado; o acesso é por URL assinada gerada a partir de storage_path.';

-- Impede regravar URL permanente na coluna (versões antigas do app).
create or replace function public.rdo_fotos_strip_url()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.url := null;
  return new;
end;
$$;

drop trigger if exists rdo_fotos_strip_url_trg on public.rdo_fotos;
create trigger rdo_fotos_strip_url_trg
  before insert or update on public.rdo_fotos
  for each row execute function public.rdo_fotos_strip_url();

-- A policy de leitura (rdo_fotos_storage_select -> can_read_rdo) já existe e passa
-- a ser efetivamente aplicada: master, autor do RDO e membros ativos da obra
-- (cliente apenas após aprovação).
