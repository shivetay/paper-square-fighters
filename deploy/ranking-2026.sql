-- Jednorazowo przed 31.12.2026 23:00 UTC: ranking nie zeruje się na koniec 2026, tylko 31.12.2027 (ADR 0035).
-- Tylko przy zatrzymanej Nakamie, bo harmonogram czyta ona przy starcie. Ponowne uruchomienie nic nie zmienia.
BEGIN;

UPDATE leaderboard SET reset_schedule = '0 23 31 12 * 2027-2099'
WHERE id IN ('moment_points', 'frenzy_points', 'combo_points') AND reset_schedule = '0 23 31 12 *';

-- Każdy wynik ma własny termin wygaśnięcia; bez przesunięcia zniknąłby z rankingu od razu po starcie.
UPDATE leaderboard_record SET expiry_time = '2027-12-31 23:00:00+00'
WHERE leaderboard_id IN ('moment_points', 'frenzy_points', 'combo_points') AND expiry_time = '2026-12-31 23:00:00+00';

COMMIT;

SELECT l.id, l.reset_schedule, r.expiry_time, count(r.owner_id) AS wyniki
FROM leaderboard l LEFT JOIN leaderboard_record r ON r.leaderboard_id = l.id
WHERE l.id IN ('moment_points', 'frenzy_points', 'combo_points')
GROUP BY 1, 2, 3 ORDER BY 1, 3;
