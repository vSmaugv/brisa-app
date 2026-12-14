-- Brisa · Protección de préstamos (14/12)
-- Los préstamos quedan como registro permanente: solo se permite lo que la app hace
-- (sumar devoluciones y cerrar). No borra ni modifica datos existentes.
-- Se puede ejecutar más de una vez sin problema.

create or replace function public.loans_guard()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    new.out_by_id := auth.uid();
    new.created_at := now();
    new.returned := coalesce(new.returned, 0);
    if new.returned > new.qty then raise exception 'No se puede devolver más de lo que salió.'; end if;
    return new;
  end if;
  -- UPDATE: lo que salió, quién, para quién y cuándo no se cambia
  if new.item_id is distinct from old.item_id or new.item_name is distinct from old.item_name
     or new.qty is distinct from old.qty or new.borrower is distinct from old.borrower
     or new.requested_by is distinct from old.requested_by or new.grp is distinct from old.grp
     or new.purpose is distinct from old.purpose or new.out_by is distinct from old.out_by
     or new.out_by_id is distinct from old.out_by_id or new.created_at is distinct from old.created_at then
    raise exception 'Los datos de la salida no se pueden modificar.';
  end if;
  if new.returned < old.returned then raise exception 'No se puede descontar una devolución ya registrada.'; end if;
  if new.returned > new.qty then raise exception 'No se puede devolver más de lo que salió.'; end if;
  if old.closed and not new.closed then raise exception 'Un préstamo cerrado no se puede reabrir.'; end if;
  return new;
end $$;

drop trigger if exists loans_guard on public.loans;
create trigger loans_guard before insert or update on public.loans
  for each row execute function public.loans_guard();
