$ErrorActionPreference = "Stop"
$dataDir = Split-Path -Parent $MyInvocation.MyCommand.Path

$configJson = Get-Content -Raw -Encoding UTF8 (Join-Path $dataDir "config.json")
$itemsJson  = Get-Content -Raw -Encoding UTF8 (Join-Path $dataDir "items.json")
$routesJson = Get-Content -Raw -Encoding UTF8 (Join-Path $dataDir "idos-routes.json")
$eventsJson = Get-Content -Raw -Encoding UTF8 (Join-Path $dataDir "events.json")

$config = $configJson | ConvertFrom-Json
$items  = $itemsJson  | ConvertFrom-Json
$routes = $routesJson | ConvertFrom-Json
$events = $eventsJson | ConvertFrom-Json

$csharp = @'
using System;
using System.Collections.Generic;

namespace ExpresSim {
    public class Penalty {
        public int Money;
        public int Nerves;
        public int Slip;
        public bool LoseTicket;
    }

    public class EventCard {
        public string Id;
        public string Category;
        public string Difficulty;
        public List<string> Tags = new List<string>();
        public Penalty FailPenalty = new Penalty();
        public Penalty MitigatedPenalty = new Penalty();
        public Penalty NoTicketPenalty;
        public bool HasSpecialDebuff;
    }

    public class RouteStep {
        public int StepIndex;
        public string Kind;
        public bool HasEvent;
        public string EventCategory;
        public string FixedEventId;
        public bool CheckSlip;
        public bool HasShop;
        public bool IsSwitch;
        public bool RiskyBranchHasEvent;
        public int RiskyBranchRewardMoney;
    }

    public class RouteDef {
        public string Id;
        public List<RouteStep> Steps = new List<RouteStep>();
    }

    public class ItemDef {
        public string Id;
        public int Cost;
        public int Copies;
        public string Usage;
    }

    public class PlayerState {
        public int StepIndex;
        public int Money;
        public int Nerves;
        public int Slip;
        public bool HasTicket;
        public bool SkipNextTurn;
        public bool NextMainDebuff;
        public bool FreeSabotage;
        public bool PowerbankSlipWaiverUsed;
        public bool BeerCrateCancelUsed;
        public bool BoughtLegendary;
        public string ChosenRiskyBranch;
        public EventCard PendingSabotage;
        public List<string> Items = new List<string>();
        public int ZeroNervesTurns;
        public int MissedTrains;
        public int ItemsBought;
        public int BonusCoins;
        public int SabotagesPlayed;
        public int SabotagesHit;
    }

    public enum Strategy { Balanced, Shopper, Saboteur, Hoarder }
    public enum BranchPolicy { Calm, Risky, Random }

    public class SkillProfile {
        public string Name;
        public double MainProb;
        public double MiniProb;
        public double BonusProb;
    }

    public class SimEngine {
        public int StartingMoney;
        public int MaxMoney;
        public int StartingNerves;
        public int MaxNerves;
        public int StartingSlip;
        public int MaxSlipBeforePenalty;
        public int CoopMaxRounds;
        public int InventoryCap;
        public int SabotageCost;

        public Dictionary<string, RouteDef> Routes = new Dictionary<string, RouteDef>();
        public Dictionary<string, EventCard> EventsById = new Dictionary<string, EventCard>();
        public List<EventCard> AllEvents = new List<EventCard>();
        public List<ItemDef> AllItems = new List<ItemDef>();
        public Dictionary<string, int> ItemCosts = new Dictionary<string, int>();
        public List<string> ItemDeckPool = new List<string>();
        private Random rng = new Random(42);

        public void BuildItemDeckPool() {
            ItemDeckPool.Clear();
            ItemCosts.Clear();
            foreach (var it in AllItems) {
                ItemCosts[it.Id] = it.Cost;
                for (int i = 0; i < it.Copies; i++) ItemDeckPool.Add(it.Id);
            }
        }

        private int RollSingle(bool use2d6) {
            if (use2d6) return rng.Next(1, 7) + rng.Next(1, 7);
            return rng.Next(1, 21);
        }

        private int RollDice(bool use2d6, bool hasAdvantage, bool hasDisadvantage, out bool critFail, out bool critSuccess) {
            int r;
            if (hasAdvantage && !hasDisadvantage) {
                r = Math.Max(RollSingle(use2d6), RollSingle(use2d6));
            } else if (hasDisadvantage && !hasAdvantage) {
                r = Math.Min(RollSingle(use2d6), RollSingle(use2d6));
            } else {
                r = RollSingle(use2d6);
            }
            if (use2d6) {
                critFail = (r == 2);
                critSuccess = (r == 12);
            } else {
                critFail = (r == 1);
                critSuccess = (r == 20);
            }
            return r;
        }

        private int Threshold(string diff, bool use2d6) {
            if (use2d6) {
                if (diff == "EASY") return 6;
                if (diff == "MEDIUM") return 8;
                if (diff == "HARD") return 9;
                return 10;
            } else {
                if (diff == "EASY") return 8;
                if (diff == "MEDIUM") return 12;
                if (diff == "HARD") return 16;
                return 18;
            }
        }

        private EventCard PickEvent(RouteStep step, bool useRiskyBranch) {
            if (!string.IsNullOrEmpty(step.FixedEventId) && EventsById.ContainsKey(step.FixedEventId)) {
                return EventsById[step.FixedEventId];
            }
            string cat = step.EventCategory;
            if (step.IsSwitch && useRiskyBranch) cat = "border";
            var matches = new List<EventCard>();
            foreach (var ev in AllEvents) {
                if (ev.Category == cat && string.IsNullOrEmpty(ev.Id) == false) {
                    if (ev.Id == "evt_hub_bohumin_shunting" || ev.Id == "evt_hub_wroclaw_night" || ev.Id == "evt_station_warszawa_zachodnia") continue;
                    matches.Add(ev);
                }
            }
            if (matches.Count == 0) {
                foreach (var ev in AllEvents) if (ev.Category != "duel_sabotage") matches.Add(ev);
            }
            return matches[rng.Next(matches.Count)];
        }

        private void ApplyPenalty(PlayerState p, Penalty pen, ref int sharedMoney, ref int sharedSlip, bool isCoop) {
            if (pen == null) return;
            int m = isCoop ? sharedMoney : p.Money;
            if (pen.Money < 0) {
                int cost = -pen.Money;
                if (m >= cost) {
                    m -= cost;
                } else {
                    m = 0;
                    p.Nerves = Math.Max(0, p.Nerves - 2);
                }
                if (isCoop) sharedMoney = m; else p.Money = m;
            }
            if (pen.Nerves < 0) {
                int loss = -pen.Nerves;
                if (p.Items.Contains("anc_headphones")) {
                    loss = Math.Max(0, loss - 1);
                }
                p.Nerves = Math.Max(0, p.Nerves - loss);
            }
            if (pen.Slip > 0) {
                if (isCoop) sharedSlip += pen.Slip; else p.Slip += pen.Slip;
            }
            if (pen.LoseTicket) {
                if (!p.Items.Contains("powerbank")) {
                    p.HasTicket = false;
                }
            }
        }

        private void UseAutoConsumables(PlayerState p) {
            while (p.Nerves <= 5 && p.Items.Contains("coffee_thermos")) {
                p.Items.Remove("coffee_thermos");
                p.Nerves = Math.Min(MaxNerves, p.Nerves + 2);
            }
            if (p.Nerves <= 3 && p.Items.Contains("schnitzel_kabanos")) {
                p.Items.Remove("schnitzel_kabanos");
                p.Nerves = Math.Min(MaxNerves, p.Nerves + 1);
            }
            if (p.Nerves <= 2 && p.Items.Contains("soplica")) {
                p.Items.Remove("soplica");
                p.Nerves = Math.Min(MaxNerves, p.Nerves + 3);
            }
        }

        private void ResolveEvent(PlayerState p, EventCard ev, double miniProb, bool use2d6, bool isDuel, ref int sharedMoney, ref int sharedSlip, bool isCoop, bool isRiskySwitch) {
            if (ev == null) return;

            if (ev.HasSpecialDebuff) {
                if (p.Items.Contains("beer_crate") && !p.BeerCrateCancelUsed) {
                    p.BeerCrateCancelUsed = true;
                    return;
                }
                p.NextMainDebuff = true;
                return;
            }

            if (ev.NoTicketPenalty != null && !p.HasTicket) {
                ApplyPenalty(p, ev.NoTicketPenalty, ref sharedMoney, ref sharedSlip, isCoop);
                return;
            }

            if (p.Items.Contains("beer_crate") && !p.BeerCrateCancelUsed && (ev.Category == "duel_sabotage" || ev.Difficulty == "HARD" || ev.Difficulty == "EXTREME")) {
                p.BeerCrateCancelUsed = true;
                return;
            }

            if ((ev.Tags.Contains("passenger") || ev.Tags.Contains("crowd")) && p.Items.Contains("schnitzel_kabanos")) {
                p.Items.Remove("schnitzel_kabanos");
                return;
            }

            bool hasAdv = (p.Items.Contains("soplica") || p.Items.Contains("beer_crate"));
            bool hasDis = (p.Nerves == 0);
            int bonus = 0;

            if (p.Items.Contains("powerbank") && (ev.Tags.Contains("transfer") || ev.Tags.Contains("navigation") || ev.Tags.Contains("tech"))) {
                bonus += use2d6 ? 2 : 3;
            }
            if (p.Items.Contains("anc_headphones") && (ev.Tags.Contains("noise") || ev.Tags.Contains("crowd") || ev.Tags.Contains("night") || ev.Tags.Contains("audio"))) {
                bonus += use2d6 ? 2 : 3;
            }

            bool critFail, critSucc;
            int roll = RollDice(use2d6, hasAdv, hasDis, out critFail, out critSucc);
            int target = Threshold(ev.Difficulty, use2d6);
            bool passed = critSucc || (!critFail && roll + bonus >= target);

            // Pocket dictionary: 1x reroll on matching tags
            if (!passed && p.Items.Contains("pocket_dictionary") && (ev.Tags.Contains("ticket_office") || ev.Tags.Contains("conductor") || ev.Tags.Contains("lang"))) {
                p.Items.Remove("pocket_dictionary");
                roll = RollDice(use2d6, hasAdv, hasDis, out critFail, out critSucc);
                passed = critSucc || (!critFail && roll + bonus >= target);
            }

            if (critSucc) {
                if (isDuel && !p.FreeSabotage && p.Nerves >= 4) {
                    p.FreeSabotage = true;
                } else if (isCoop && sharedMoney <= 2) {
                    sharedMoney = Math.Min(MaxMoney, sharedMoney + 2);
                } else if (p.Nerves <= 6) {
                    p.Nerves = Math.Min(MaxNerves, p.Nerves + 3);
                } else if (p.Items.Count < InventoryCap) {
                    p.Items.Add(ItemDeckPool[rng.Next(ItemDeckPool.Count)]);
                } else {
                    p.Nerves = Math.Min(MaxNerves, p.Nerves + 3);
                }
            }

            if (passed) {
                if (isRiskySwitch) {
                    if (isCoop) sharedMoney = Math.Min(MaxMoney, sharedMoney + 1);
                    else p.Money = Math.Min(MaxMoney, p.Money + 1);
                }
                return;
            }

            // Critical Miss (1 on D20 / 2 on 2d6): immediate FailPenalty WITHOUT 30s rescue
            if (critFail) {
                ApplyPenalty(p, ev.FailPenalty, ref sharedMoney, ref sharedSlip, isCoop);
                UseAutoConsumables(p);
                return;
            }

            // Failed roll -> 30s mini-challenge rescue (quiet_zone_pass can extend timer)
            double effMini = miniProb;
            if (rng.NextDouble() >= effMini && p.Items.Contains("quiet_zone_pass")) {
                p.Items.Remove("quiet_zone_pass");
                effMini += 0.20;
            }
            if (rng.NextDouble() < effMini) {
                ApplyPenalty(p, ev.MitigatedPenalty, ref sharedMoney, ref sharedSlip, isCoop);
            } else {
                ApplyPenalty(p, ev.FailPenalty, ref sharedMoney, ref sharedSlip, isCoop);
            }
            UseAutoConsumables(p);
        }

        private void ResolveSlipCheck(PlayerState p, ref int sharedMoney, ref int sharedSlip, bool isCoop) {
            int slip = isCoop ? sharedSlip : p.Slip;
            if (slip == 0) return;

            if (p.Items.Contains("powerbank") && !p.PowerbankSlipWaiverUsed) {
                p.PowerbankSlipWaiverUsed = true;
                slip--;
                if (isCoop) sharedSlip = slip; else p.Slip = slip;
                if (slip == 0) return;
            }

            if (slip <= MaxSlipBeforePenalty) {
                int money = isCoop ? sharedMoney : p.Money;
                // Pay greedily using money first if nerves <= 5, or balance
                int paid = 0;
                for (int i = 0; i < slip; i++) {
                    if (money > 0 && (p.Nerves <= 6 || money >= 3)) {
                        money--;
                        paid++;
                    } else if (p.Nerves > 1) {
                        p.Nerves--;
                        paid++;
                    } else if (money > 0) {
                        money--;
                        paid++;
                    }
                }
                if (isCoop) sharedMoney = money; else p.Money = money;
                if (paid == slip) {
                    if (isCoop) sharedSlip = 0; else p.Slip = 0;
                    return;
                }
            }

            // Missed train (3+ slip or couldn't pay)
            if (isCoop) sharedSlip = 0; else p.Slip = 0;
            p.SkipNextTurn = true;
            p.MissedTrains++;
        }

        private void DoShop(PlayerState p, Strategy strat, ref int sharedMoney, bool isCoop) {
            if (strat == Strategy.Hoarder) return;
            if (strat == Strategy.Saboteur && !isCoop) return;
            if (p.Items.Count >= InventoryCap && p.HasTicket) return;

            int money = isCoop ? sharedMoney : p.Money;
            if (money <= 0) return;

            // Offer 3 random items
            var offer = new List<string>();
            for (int i = 0; i < 3; i++) offer.Add(ItemDeckPool[rng.Next(ItemDeckPool.Count)]);

            // Priority: restore lost ticket, then legendary, then permanent rare, then utility/consumables
            if (!p.HasTicket && offer.Contains("replacement_ticket") && money >= 2) {
                money -= 2;
                p.HasTicket = true;
                p.ItemsBought++;
            }
            string[] priority = new string[] { "beer_crate", "soplica", "anc_headphones", "powerbank", "loyalty_card", "replacement_ticket", "coffee_thermos", "pocket_dictionary", "quiet_zone_pass", "schnitzel_kabanos" };
            foreach (var pref in priority) {
                if (!offer.Contains(pref)) continue;
                int cost = ItemCosts[pref];
                if (money < cost) continue;
                if ((pref == "anc_headphones" || pref == "powerbank" || pref == "soplica" || pref == "beer_crate") && p.Items.Contains(pref)) continue;
                if (p.Items.Count >= InventoryCap) break;
                if (strat == Strategy.Balanced && cost == 1 && money - cost < 1) continue;
                money -= cost;
                p.Items.Add(pref);
                p.ItemsBought++;
                if (pref == "soplica" || pref == "beer_crate") p.BoughtLegendary = true;
                break;
            }
            if (isCoop) sharedMoney = money; else p.Money = money;
        }

        private EventCard PickSabotage(PlayerState attacker, PlayerState defender) {
            var sabDeck = new List<EventCard>();
            foreach (var ev in AllEvents) if (ev.Category == "duel_sabotage") sabDeck.Add(ev);
            int idx1 = rng.Next(sabDeck.Count);
            int idx2 = rng.Next(sabDeck.Count);
            EventCard c1 = sabDeck[idx1];
            EventCard c2 = sabDeck[idx2];

            // Smart choice: strict_conductor if defender lacks ticket, platform_change if defender has slip, else party/announcement
            if (!defender.HasTicket) {
                if (c1.Id == "evt_sabotage_strict_conductor") return c1;
                if (c2.Id == "evt_sabotage_strict_conductor") return c2;
            }
            if (defender.Slip >= 1) {
                if (c1.Id == "evt_sabotage_platform_change") return c1;
                if (c2.Id == "evt_sabotage_platform_change") return c2;
            }
            if (defender.Nerves <= 3) {
                if (c1.Id == "evt_sabotage_party_compartment") return c1;
                if (c2.Id == "evt_sabotage_party_compartment") return c2;
            }
            return c1;
        }

        public string RunCoop(string routeId, SkillProfile skill, bool use2d6, int games) {
            RouteDef route = Routes[routeId];
            int wins = 0, collapses = 0, timeouts = 0;
            double sumRounds = 0, sumMoney = 0, sumNerves = 0, sumMissed = 0, sumItems = 0, sumBonus = 0;

            for (int g = 0; g < games; g++) {
                PlayerState team = new PlayerState { Money = StartingMoney, Nerves = StartingNerves, HasTicket = true };
                int sharedMoney = StartingMoney;
                int sharedSlip = StartingSlip;
                int sharedStep = 0;
                bool won = false, collapsed = false;
                int rounds = 0;
                bool riskySwitch = (rng.NextDouble() < 0.5);

                while (rounds < CoopMaxRounds) {
                    rounds++;

                    if (team.SkipNextTurn) {
                        team.SkipNextTurn = false;
                        if (sharedStep == route.Steps.Count - 1) { won = true; break; }
                        continue;
                    }

                    RouteStep step = route.Steps[sharedStep];
                    bool isRisky = (step.IsSwitch && riskySwitch);
                    if (step.HasEvent || (step.IsSwitch && riskySwitch && step.RiskyBranchHasEvent)) {
                        EventCard ev = PickEvent(step, riskySwitch);
                        ResolveEvent(team, ev, skill.MiniProb, use2d6, false, ref sharedMoney, ref sharedSlip, true, isRisky);
                    }

                    if (team.Nerves == 0) { collapsed = true; break; }

                    // Main challenge
                    bool mainWon = (rng.NextDouble() < skill.MainProb);
                    if (!mainWon && team.Items.Contains("quiet_zone_pass")) {
                        team.Items.Remove("quiet_zone_pass");
                        mainWon = (rng.NextDouble() < 0.15);
                    }
                    if (!mainWon && team.Items.Contains("replacement_ticket")) {
                        team.Items.Remove("replacement_ticket");
                        mainWon = (rng.NextDouble() < skill.MainProb);
                    }
                    if (mainWon) {
                        if (rng.NextDouble() < skill.BonusProb) {
                            int gain = 1;
                            if (team.Items.Contains("loyalty_card")) {
                                team.Items.Remove("loyalty_card");
                                gain = 2;
                            }
                            int added = Math.Min(MaxMoney - sharedMoney, gain);
                            sharedMoney += added;
                            team.BonusCoins += added;
                        }
                        sharedStep++;
                        RouteStep arrived = route.Steps[sharedStep];
                        if (arrived.CheckSlip) {
                            ResolveSlipCheck(team, ref sharedMoney, ref sharedSlip, true);
                        }
                        if (sharedStep == route.Steps.Count - 1 && !team.SkipNextTurn) {
                            won = true;
                            break;
                        }
                    }

                    if (route.Steps[sharedStep].HasShop) {
                        DoShop(team, Strategy.Balanced, ref sharedMoney, true);
                    }
                    if (team.Nerves == 0) { collapsed = true; break; }
                }

                if (won) wins++;
                else if (collapsed) collapses++;
                else timeouts++;
                sumRounds += rounds;
                sumMoney += sharedMoney;
                sumNerves += team.Nerves;
                sumMissed += team.MissedTrains;
                sumItems += team.ItemsBought;
                sumBonus += team.BonusCoins;
            }

            return string.Format("Coop {0,-8} | {1,-8} | {2,-5} | Win: {3,5:F1}% | Coll: {4,5:F1}% | Time: {5,5:F1}% | Rds: {6,4:F1} | End$: {7,4:F1} | EndN: {8,4:F1} | Miss: {9,4:F2} | Itm: {10,4:F2} | Bonus$: {11,4:F2}",
                routeId, skill.Name, use2d6 ? "2d6" : "d20",
                100.0 * wins / games, 100.0 * collapses / games, 100.0 * timeouts / games,
                sumRounds / games, sumMoney / games, sumNerves / games,
                sumMissed / games, sumItems / games, sumBonus / games);
        }

        private void StepDuelPlayer(PlayerState p, PlayerState opp, RouteDef route, SkillProfile skill, bool use2d6, Strategy strat, BranchPolicy branchPol) {
            if (p.Nerves == 0) p.ZeroNervesTurns++;

            if (p.SkipNextTurn) {
                p.SkipNextTurn = false;
                return;
            }

            RouteStep step = route.Steps[p.StepIndex];
            bool useRisky = (branchPol == BranchPolicy.Risky) || (branchPol == BranchPolicy.Random && p.StepIndex == 7 && p.ChosenRiskyBranch == "risky");
            if (step.IsSwitch && branchPol == BranchPolicy.Random && string.IsNullOrEmpty(p.ChosenRiskyBranch)) {
                useRisky = (rng.NextDouble() < 0.5);
                p.ChosenRiskyBranch = useRisky ? "risky" : "calm";
            }

            int dummyMoney = 0, dummySlip = 0;
            if (p.PendingSabotage != null) {
                EventCard sab = p.PendingSabotage;
                p.PendingSabotage = null;
                p.SabotagesHit++;
                ResolveEvent(p, sab, skill.MiniProb, use2d6, true, ref dummyMoney, ref dummySlip, false, false);
            } else if (step.HasEvent || (step.IsSwitch && useRisky && step.RiskyBranchHasEvent)) {
                EventCard ev = PickEvent(step, useRisky);
                ResolveEvent(p, ev, skill.MiniProb, use2d6, true, ref dummyMoney, ref dummySlip, false, step.IsSwitch && useRisky);
            }

            // Main challenge
            double effProb = skill.MainProb;
            if (p.Nerves == 0) effProb -= 0.20;
            if (p.NextMainDebuff) { effProb -= 0.25; p.NextMainDebuff = false; }
            if (effProb < 0.05) effProb = 0.05;

            bool mainWon = (rng.NextDouble() < effProb);
            if (!mainWon && p.Items.Contains("quiet_zone_pass")) {
                p.Items.Remove("quiet_zone_pass");
                mainWon = (rng.NextDouble() < 0.15);
            }
            if (!mainWon && p.Items.Contains("replacement_ticket")) {
                p.Items.Remove("replacement_ticket");
                mainWon = (rng.NextDouble() < effProb);
            }
            if (mainWon) {
                if (rng.NextDouble() < skill.BonusProb && p.Money < MaxMoney) {
                    int gain = 1;
                    if (p.Items.Contains("loyalty_card")) {
                        p.Items.Remove("loyalty_card");
                        gain = 2;
                    }
                    int added = Math.Min(MaxMoney - p.Money, gain);
                    p.Money += added;
                    p.BonusCoins += added;
                }
                p.StepIndex++;
                RouteStep arrived = route.Steps[p.StepIndex];
                if (arrived.CheckSlip) {
                    ResolveSlipCheck(p, ref dummyMoney, ref dummySlip, false);
                }
            }

            if (p.StepIndex < route.Steps.Count - 1) {
                if (route.Steps[p.StepIndex].HasShop) {
                    DoShop(p, strat, ref dummyMoney, false);
                }

                // Sabotage phase
                bool wantSab = false;
                if (p.FreeSabotage) {
                    wantSab = true;
                } else if (strat == Strategy.Saboteur && p.Money >= SabotageCost) {
                    wantSab = true;
                } else if (strat == Strategy.Balanced && p.Money >= 4 && opp.StepIndex >= p.StepIndex - 1) {
                    wantSab = true;
                }
                if (wantSab && opp.PendingSabotage == null && opp.StepIndex < route.Steps.Count - 1) {
                    if (p.FreeSabotage) p.FreeSabotage = false;
                    else p.Money -= SabotageCost;
                    opp.PendingSabotage = PickSabotage(p, opp);
                    p.SabotagesPlayed++;
                }
            }
        }

        public string RunDuel(string label, string routeAId, string routeBId, SkillProfile skill, bool use2d6, Strategy stratA, Strategy stratB, BranchPolicy brA, BranchPolicy brB, int games) {
            RouteDef rA = Routes[routeAId];
            RouteDef rB = Routes[routeBId];
            int winA = 0, winB = 0, ties = 0;
            double sumRounds = 0, sumZeroA = 0, sumZeroB = 0, sumSabA = 0, sumSabB = 0, sumMissA = 0, sumMissB = 0, sumMoneyA = 0, sumMoneyB = 0;

            for (int g = 0; g < games; g++) {
                PlayerState pA = new PlayerState { Money = StartingMoney, Nerves = StartingNerves, HasTicket = true };
                PlayerState pB = new PlayerState { Money = StartingMoney, Nerves = StartingNerves, HasTicket = true };
                int rounds = 0;
                while (rounds < 50) {
                    rounds++;
                    StepDuelPlayer(pA, pB, rA, skill, use2d6, stratA, brA);
                    StepDuelPlayer(pB, pA, rB, skill, use2d6, stratB, brB);

                    bool doneA = (pA.StepIndex == rA.Steps.Count - 1 && !pA.SkipNextTurn);
                    bool doneB = (pB.StepIndex == rB.Steps.Count - 1 && !pB.SkipNextTurn);
                    if (doneA && doneB) {
                        int itemValA = 0, itemValB = 0;
                        foreach (var id in pA.Items) if (ItemCosts.ContainsKey(id)) itemValA += ItemCosts[id];
                        foreach (var id in pB.Items) if (ItemCosts.ContainsKey(id)) itemValB += ItemCosts[id];
                        int sA = pA.Money + pA.Nerves + itemValA;
                        int sB = pB.Money + pB.Nerves + itemValB;
                        if (sA > sB) winA++;
                        else if (sB > sA) winB++;
                        else ties++;
                        break;
                    } else if (doneA) {
                        winA++;
                        break;
                    } else if (doneB) {
                        winB++;
                        break;
                    }
                }
                sumRounds += rounds;
                sumZeroA += (pA.ZeroNervesTurns > 0 ? 1 : 0);
                sumZeroB += (pB.ZeroNervesTurns > 0 ? 1 : 0);
                sumSabA += pA.SabotagesPlayed;
                sumSabB += pB.SabotagesPlayed;
                sumMissA += pA.MissedTrains;
                sumMissB += pB.MissedTrains;
                sumMoneyA += pA.Money;
                sumMoneyB += pB.Money;
            }

            return string.Format("{0,-28} | A:{1,5:F1}% B:{2,5:F1}% Tie:{3,4:F1}% | Rds:{4,4:F1} | 0Nerv:{5,4:F1}%/{6,4:F1}% | Sab:{7,4:F2}/{8,4:F2} | Miss:{9,4:F2}/{10,4:F2} | End$:{11,3:F1}/{12,3:F1}",
                label, 100.0 * winA / games, 100.0 * winB / games, 100.0 * ties / games,
                sumRounds / games, 100.0 * sumZeroA / games, 100.0 * sumZeroB / games,
                sumSabA / games, sumSabB / games, sumMissA / games, sumMissB / games,
                sumMoneyA / games, sumMoneyB / games);
        }

        public string RunLegendaryReport(string routeId, SkillProfile skill, int games) {
            RouteDef r = Routes[routeId];
            int legGamesAOnly = 0, legWinsAOnly = 0, totalLegSeen = 0;
            for (int g = 0; g < games; g++) {
                PlayerState pA = new PlayerState { Money = StartingMoney, Nerves = StartingNerves, HasTicket = true };
                PlayerState pB = new PlayerState { Money = StartingMoney, Nerves = StartingNerves, HasTicket = true };
                int rounds = 0;
                int winner = 0;
                while (rounds < 50) {
                    rounds++;
                    StepDuelPlayer(pA, pB, r, skill, false, Strategy.Balanced, BranchPolicy.Calm);
                    StepDuelPlayer(pB, pA, r, skill, false, Strategy.Balanced, BranchPolicy.Calm);
                    bool doneA = (pA.StepIndex == r.Steps.Count - 1 && !pA.SkipNextTurn);
                    bool doneB = (pB.StepIndex == r.Steps.Count - 1 && !pB.SkipNextTurn);
                    if (doneA && doneB) { winner = (pA.Money + pA.Nerves >= pB.Money + pB.Nerves) ? 1 : 2; break; }
                    if (doneA) { winner = 1; break; }
                    if (doneB) { winner = 2; break; }
                }
                if (pA.BoughtLegendary || pB.BoughtLegendary) totalLegSeen++;
                if (pA.BoughtLegendary && !pB.BoughtLegendary) {
                    legGamesAOnly++;
                    if (winner == 1) legWinsAOnly++;
                }
            }
            double appearPct = 100.0 * totalLegSeen / games;
            double winPct = legGamesAOnly > 0 ? (100.0 * legWinsAOnly / legGamesAOnly) : 0.0;
            return string.Format("Legendary Impact (N={0}) | AppearedInGames: {1,4:F1}% | A-Bought-Leg-Only Games: {2} | WinRateWithLeg: {3,5:F1}%",
                games, appearPct, legGamesAOnly, winPct);
        }
    }
}
'@

Add-Type -TypeDefinition $csharp -Language CSharp

$engine = New-Object ExpresSim.SimEngine
$engine.StartingMoney = $config.constants.startingMoney
$engine.MaxMoney = $config.constants.maxMoney
$engine.StartingNerves = $config.constants.startingNerves
$engine.MaxNerves = $config.constants.maxNerves
$engine.StartingSlip = $config.constants.startingSlip
$engine.MaxSlipBeforePenalty = $config.constants.maxSlipBeforePenalty
$engine.CoopMaxRounds = $config.constants.coopMaxRounds
$engine.InventoryCap = $config.constants.inventoryCapacity
$engine.SabotageCost = $config.constants.duelSabotageCost

foreach ($it in $items) {
    $d = New-Object ExpresSim.ItemDef
    $d.Id = $it.id; $d.Cost = [int]$it.cost; $d.Copies = [int]$it.copiesInDeck; $d.Usage = $it.usage
    $engine.AllItems.Add($d)
}
$engine.BuildItemDeckPool()

function Convert-Penalty($p) {
    $res = New-Object ExpresSim.Penalty
    if ($null -eq $p) { return $res }
    if ($null -ne $p.money) { $res.Money = [int]$p.money }
    if ($null -ne $p.nerves) { $res.Nerves = [int]$p.nerves }
    if ($null -ne $p.slip) { $res.Slip = [int]$p.slip }
    if ($null -ne $p.loseTicket) { $res.LoseTicket = [bool]$p.loseTicket }
    return $res
}

foreach ($ev in $events) {
    $e = New-Object ExpresSim.EventCard
    $e.Id = $ev.id
    $e.Category = $ev.category
    $e.Difficulty = if ($null -eq $ev.difficulty) { "MEDIUM" } else { $ev.difficulty }
    foreach ($t in $ev.tags) { $e.Tags.Add($t) }
    $e.FailPenalty = Convert-Penalty $ev.penaltyOnFail
    if ($null -ne $ev.miniChallenge) {
        $e.MitigatedPenalty = Convert-Penalty $ev.miniChallenge.mitigatedPenalty
    }
    if ($null -ne $ev.noTicketPenalty) {
        $e.NoTicketPenalty = Convert-Penalty $ev.noTicketPenalty
    }
    if ($null -ne $ev.specialEffect) {
        $e.HasSpecialDebuff = $true
    }
    $engine.EventsById[$e.Id] = $e
    $engine.AllEvents.Add($e)
}

foreach ($r in $routes) {
    $rd = New-Object ExpresSim.RouteDef
    $rd.Id = $r.id
    foreach ($s in $r.steps) {
        $rs = New-Object ExpresSim.RouteStep
        $rs.StepIndex = [int]$s.stepIndex
        $rs.Kind = $s.kind
        $rs.HasEvent = [bool]$s.hasEvent
        $rs.EventCategory = if ($null -eq $s.eventCategory) { "" } else { $s.eventCategory }
        $rs.FixedEventId = if ($null -eq $s.fixedEventId) { "" } else { $s.fixedEventId }
        $rs.CheckSlip = [bool]$s.checkSlip
        $rs.HasShop = [bool]$s.hasShop
        $rs.IsSwitch = ($s.kind -eq "switch")
        if ($rs.IsSwitch -and $null -ne $s.branches -and $s.branches.Count -ge 2) {
            $rs.RiskyBranchHasEvent = [bool]$s.branches[1].hasEvent
            if ($null -ne $s.branches[1].rewardOnSuccess -and $null -ne $s.branches[1].rewardOnSuccess.money) {
                $rs.RiskyBranchRewardMoney = [int]$s.branches[1].rewardOnSuccess.money
            }
        }
        $rd.Steps.Add($rs)
    }
    $engine.Routes[$rd.Id] = $rd
}

$weak   = New-Object ExpresSim.SkillProfile -Property @{ Name = "Weak";   MainProb = 0.60; MiniProb = 0.55; BonusProb = 0.15 }
$avg    = New-Object ExpresSim.SkillProfile -Property @{ Name = "Avg";    MainProb = 0.75; MiniProb = 0.70; BonusProb = 0.25 }
$strong = New-Object ExpresSim.SkillProfile -Property @{ Name = "Strong"; MainProb = 0.85; MiniProb = 0.80; BonusProb = 0.35 }

$N = 3000
Write-Host "=== 1. COOP BALANCE (N=$N per config) ===" -ForegroundColor Cyan
foreach ($rId in @("route_1a", "route_1b")) {
    foreach ($sk in @($weak, $avg, $strong)) {
        Write-Host ($engine.RunCoop($rId, $sk, $false, $N))
    }
}

Write-Host "`n=== 2 & 3. DUEL SYMMETRY (1A vs 1B) & DICE MODEL COMPARISON (N=$N) ===" -ForegroundColor Cyan
Write-Host ($engine.RunDuel("1A vs 1B (D20, Avg)", "route_1a", "route_1b", $avg, $false, [ExpresSim.Strategy]::Balanced, [ExpresSim.Strategy]::Balanced, [ExpresSim.BranchPolicy]::Random, [ExpresSim.BranchPolicy]::Calm, $N))
Write-Host ($engine.RunDuel("1A vs 1B (2xD6, Avg)", "route_1a", "route_1b", $avg, $true, [ExpresSim.Strategy]::Balanced, [ExpresSim.Strategy]::Balanced, [ExpresSim.BranchPolicy]::Random, [ExpresSim.BranchPolicy]::Calm, $N))
Write-Host ($engine.RunCoop("route_1a", $avg, $true, $N))
Write-Host ($engine.RunCoop("route_1b", $avg, $true, $N))

Write-Host "`n=== 4. DUEL STRATEGY EXPLOIT TEST (Mirror 1A, D20, Avg, N=$N) ===" -ForegroundColor Cyan
Write-Host ($engine.RunDuel("Shopper vs Saboteur",  "route_1a", "route_1a", $avg, $false, [ExpresSim.Strategy]::Shopper,  [ExpresSim.Strategy]::Saboteur, [ExpresSim.BranchPolicy]::Calm, [ExpresSim.BranchPolicy]::Calm, $N))
Write-Host ($engine.RunDuel("Shopper vs Hoarder",   "route_1a", "route_1a", $avg, $false, [ExpresSim.Strategy]::Shopper,  [ExpresSim.Strategy]::Hoarder,  [ExpresSim.BranchPolicy]::Calm, [ExpresSim.BranchPolicy]::Calm, $N))
Write-Host ($engine.RunDuel("Saboteur vs Balanced", "route_1a", "route_1a", $avg, $false, [ExpresSim.Strategy]::Saboteur, [ExpresSim.Strategy]::Balanced, [ExpresSim.BranchPolicy]::Calm, [ExpresSim.BranchPolicy]::Calm, $N))
Write-Host ($engine.RunDuel("Shopper vs Balanced",  "route_1a", "route_1a", $avg, $false, [ExpresSim.Strategy]::Shopper,  [ExpresSim.Strategy]::Balanced, [ExpresSim.BranchPolicy]::Calm, [ExpresSim.BranchPolicy]::Calm, $N))
Write-Host ($engine.RunDuel("Hoarder vs Balanced",  "route_1a", "route_1a", $avg, $false, [ExpresSim.Strategy]::Hoarder,  [ExpresSim.Strategy]::Balanced, [ExpresSim.BranchPolicy]::Calm, [ExpresSim.BranchPolicy]::Calm, $N))

Write-Host "`n=== 5. SWITCH BRANCH STRESS-TEST (Mirror 1A, D20, Avg, N=$N) ===" -ForegroundColor Cyan
Write-Host ($engine.RunDuel("Calm(Chal) vs Risky(Zeb)", "route_1a", "route_1a", $avg, $false, [ExpresSim.Strategy]::Balanced, [ExpresSim.Strategy]::Balanced, [ExpresSim.BranchPolicy]::Calm, [ExpresSim.BranchPolicy]::Risky, $N))

Write-Host "`n=== 6. LEGENDARY ITEM IMPACT CHECK (N=5000) ===" -ForegroundColor Cyan
Write-Host ($engine.RunLegendaryReport("route_1a", $avg, 5000))
