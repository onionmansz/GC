-- Who gave us the card ("Grandma", "Work Christmas party"). Free text, optional.
alter table public.cards
  add column gifted_by text check (gifted_by is null or length(gifted_by) <= 80);

-- create_card() gains p_gifted_by (last, defaulted, so existing calls still work).
drop function public.create_card(uuid, text, bigint, text, text, text, text, text, uuid);
create function public.create_card(
  p_merchant_id           uuid,
  p_card_number           text,
  p_opening_balance_cents bigint,
  p_label                 text default null,
  p_pin                   text default null,
  p_barcode_format        text default null,
  p_barcode_value         text default null,
  p_barcode_image_path    text default null,
  p_held_by               uuid default null,
  p_gifted_by             text default null
) returns uuid
language plpgsql security invoker set search_path = '' as $$
declare
  cid uuid;
  hid uuid;
begin
  if p_opening_balance_cents is null or p_opening_balance_cents < 0 then
    raise exception 'invalid_amount' using errcode = 'P0001';
  end if;

  select household_id into hid from public.merchants where id = p_merchant_id;
  if hid is null then
    raise exception 'not_found' using errcode = 'P0001';
  end if;

  insert into public.cards (household_id, merchant_id, label, card_number, pin,
                            barcode_format, barcode_value, barcode_image_path,
                            held_by, gifted_by, balance_checked_at)
  values (hid, p_merchant_id, nullif(btrim(p_label), ''), btrim(p_card_number),
          nullif(p_pin, ''), p_barcode_format, p_barcode_value, p_barcode_image_path,
          p_held_by, nullif(btrim(p_gifted_by), ''), now())
  returning id into cid;

  if p_opening_balance_cents > 0 then
    insert into public.transactions (card_id, type, amount_cents, note)
    values (cid, 'load', p_opening_balance_cents, 'Opening balance');
  else
    -- A card added at $0 starts archived, matching the auto-archive rule.
    update public.cards set archived = true where id = cid;
  end if;
  return cid;
end $$;

revoke execute on function public.create_card(uuid, text, bigint, text, text, text, text, text, uuid, text) from public, anon;
grant execute on function public.create_card(uuid, text, bigint, text, text, text, text, text, uuid, text) to authenticated;
