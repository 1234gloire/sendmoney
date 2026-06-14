-- Corridor inverse : Congo-Brazzaville (XAF) -> Sénégal (XOF).
-- Le backend (machine à états, webhook, refund) lit le corridor : aucun autre
-- changement serveur nécessaire pour le bidirectionnel.
-- ⚠️ L'émission de remittances vers ORANGE_SEN/FREE_SEN doit être activée côté pawaPay.

insert into public.remittance_corridors (
  send_country, send_currency, receive_country, receive_currency,
  fx_rate, fee_percent, fee_fixed, fee_min, min_amount, max_amount, quote_ttl_seconds, is_active
) values (
  'COG', 'XAF', 'SEN', 'XOF',
  1, 0.0150, 0, 50, 50, 1000, 300, true
)
on conflict (send_country, receive_country, send_currency, receive_currency) do nothing;

select send_country, send_currency, receive_country, receive_currency,
       fx_rate, fee_min, min_amount, max_amount, is_active
from public.remittance_corridors
order by send_country;
