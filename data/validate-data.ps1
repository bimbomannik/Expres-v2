$ErrorActionPreference = "Stop"

$dataDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$errors = New-Object System.Collections.Generic.List[string]

function Add-Err([string]$msg) {
    $errors.Add($msg)
}

function Assert-Bilingual($obj, [string]$context) {
    if ($null -eq $obj) {
        Add-Err "$context`: missing bilingual object"
        return
    }
    if ([string]::IsNullOrWhiteSpace($obj.cz)) {
        Add-Err "$context`: missing or empty 'cz'"
    }
    if ([string]::IsNullOrWhiteSpace($obj.pl)) {
        Add-Err "$context`: missing or empty 'pl'"
    }
}

function Load-Json([string]$path) {
    if (-not (Test-Path $path)) {
        Add-Err "Missing required file: $path"
        return $null
    }
    try {
        return (Get-Content -Raw -Encoding UTF8 $path | ConvertFrom-Json)
    } catch {
        Add-Err "Invalid JSON in $path`: $($_.Exception.Message)"
        return $null
    }
}

$config = Load-Json (Join-Path $dataDir "config.json")
$items = Load-Json (Join-Path $dataDir "items.json")
$stations = Load-Json (Join-Path $dataDir "stations.json")
$routes = Load-Json (Join-Path $dataDir "idos-routes.json")
$events = Load-Json (Join-Path $dataDir "events.json")
$miniChallenges = Load-Json (Join-Path $dataDir "mini-challenges.json")

$challengeFiles = Get-ChildItem -Path (Join-Path $dataDir "challenges") -Filter "*.json" -ErrorAction SilentlyContinue
$challenges = New-Object System.Collections.Generic.List[object]
foreach ($file in $challengeFiles) {
    $loaded = Load-Json $file.FullName
    if ($null -ne $loaded) {
        foreach ($c in $loaded) {
            $challenges.Add([PSCustomObject]@{ File = $file.Name; Card = $c })
        }
    }
}

if ($errors.Count -gt 0) {
    Write-Host "VALIDATION FAILED during JSON load:" -ForegroundColor Red
    $errors | ForEach-Object { Write-Host " - $_" -ForegroundColor Red }
    exit 1
}

$allowedTags = @($config.allowedTags)
$difficultyLevels = @($config.difficultyLevels)
$miniChallengePools = @($config.miniChallengePools)
$itemRarities = @($config.itemRarities)
$allowedEffectKinds = @($config.allowedEffectKinds)
$validOrigins = @("CZ", "PL", "BOTH")
if ($null -eq $config.rules -or $null -eq $config.rules.critFailSkipsMiniChallenge -or [string]::IsNullOrWhiteSpace($config.rules.zeroNervesRollMode) -or $null -eq $config.rules.critSuccessRewards) {
    Add-Err "config.json: missing required 'rules' block"
}
$globalIds = @{}

function Register-Id([string]$id, [string]$source) {
    if ([string]::IsNullOrWhiteSpace($id)) {
        Add-Err "$source`: empty id"
        return
    }
    if ($globalIds.ContainsKey($id)) {
        Add-Err "Duplicate id '$id' in $source (already defined in $($globalIds[$id]))"
    } else {
        $globalIds[$id] = $source
    }
}

# 1. Validate Items
foreach ($item in $items) {
    Register-Id $item.id "items.json"
    Assert-Bilingual $item.name "items.json[$($item.id)].name"
    Assert-Bilingual $item.description "items.json[$($item.id)].description"
    if ($itemRarities -notcontains $item.rarity) {
        Add-Err "items.json[$($item.id)]: invalid or missing rarity '$($item.rarity)'"
    }
    if ($validOrigins -notcontains $item.origin) {
        Add-Err "items.json[$($item.id)]: invalid or missing origin '$($item.origin)'"
    }
    if ($null -eq $item.effects -or $item.effects.Count -eq 0) {
        Add-Err "items.json[$($item.id)]: missing 'effects' array"
    }
    foreach ($tag in $item.tags) {
        if ($allowedTags -notcontains $tag) {
            Add-Err "items.json[$($item.id)]: unknown tag '$tag'"
        }
    }
    foreach ($eff in $item.effects) {
        if ([string]::IsNullOrWhiteSpace($eff.kind) -or ($allowedEffectKinds -notcontains $eff.kind)) {
            Add-Err "items.json[$($item.id)]: invalid or missing effect kind '$($eff.kind)'"
        }
        if ($eff.tags) {
            foreach ($tag in $eff.tags) {
                if ($allowedTags -notcontains $tag) {
                    Add-Err "items.json[$($item.id)]: unknown effect tag '$tag'"
                }
            }
        }
    }
}

# 2. Validate Stations & Symmetric Graph
$stationMap = @{}
foreach ($st in $stations) {
    Register-Id $st.id "stations.json"
    $stationMap[$st.id] = $st
    if ($null -eq $st.coords -or $null -eq $st.coords.x -or $null -eq $st.coords.y) {
        Add-Err "stations.json[$($st.id)]: missing coords"
    }
}
foreach ($st in $stations) {
    foreach ($nb in $st.neighbors) {
        if (-not $stationMap.ContainsKey($nb)) {
            Add-Err "stations.json[$($st.id)]: neighbor '$nb' does not exist"
        } elseif ($stationMap[$nb].neighbors -notcontains $st.id) {
            Add-Err "stations.json: asymmetric neighbor link '$($st.id)' -> '$nb'"
        }
    }
}

# 2.5 Validate Mini-Challenges
$poolCounts = @{}
foreach ($pool in $miniChallengePools) {
    $poolCounts[$pool] = 0
}
foreach ($mc in $miniChallenges) {
    Register-Id $mc.id "mini-challenges.json"
    Assert-Bilingual $mc.prompt "mini-challenges.json[$($mc.id)].prompt"
    if ($miniChallengePools -notcontains $mc.pool) {
        Add-Err "mini-challenges.json[$($mc.id)]: unknown pool '$($mc.pool)'"
    } else {
        $poolCounts[$mc.pool]++
    }
}
foreach ($pool in $miniChallengePools) {
    if ($poolCounts[$pool] -lt 3) {
        Add-Err "mini-challenges.json: pool '$pool' has only $($poolCounts[$pool]) items (minimum 3)"
    }
}

# 3. Validate Events
$eventMap = @{}
$eventCategories = @{}
foreach ($ev in $events) {
    Register-Id $ev.id "events.json"
    $eventMap[$ev.id] = $ev
    $eventCategories[$ev.category] = $true
    Assert-Bilingual $ev.title "events.json[$($ev.id)].title"
    Assert-Bilingual $ev.story "events.json[$($ev.id)].story"
    foreach ($tag in $ev.tags) {
        if ($allowedTags -notcontains $tag) {
            Add-Err "events.json[$($ev.id)]: unknown tag '$tag'"
        }
    }
    if ($null -ne $ev.difficulty -and ($difficultyLevels -notcontains $ev.difficulty)) {
        Add-Err "events.json[$($ev.id)]: invalid difficulty '$($ev.difficulty)'"
    }
    if ($null -ne $ev.miniChallenge) {
        if ($miniChallengePools -notcontains $ev.miniChallenge.pool) {
            Add-Err "events.json[$($ev.id)].miniChallenge: unknown pool '$($ev.miniChallenge.pool)'"
        }
    } elseif ($null -eq $ev.specialEffect) {
        Add-Err "events.json[$($ev.id)]: must have either 'miniChallenge' or 'specialEffect'"
    }
}

# 4. Validate Routes & Duel Pairs
$pairGroups = @{}
foreach ($route in $routes) {
    Register-Id $route.id "idos-routes.json"
    Assert-Bilingual $route.name "idos-routes.json[$($route.id)].name"

    foreach ($mod in $route.regionalModules) {
        $modPath = Join-Path (Join-Path $dataDir "challenges") "region-$mod.json"
        if (-not (Test-Path $modPath)) {
            Add-Err "idos-routes.json[$($route.id)]: missing challenge file for module '$mod' ($modPath)"
        }
    }

    $actualMoves = 0
    $actualWaits = 0
    $actualShops = 0
    $actualEvents = 0

    foreach ($step in $route.steps) {
        if ($step.stationId -and (-not $stationMap.ContainsKey($step.stationId))) {
            Add-Err "idos-routes.json[$($route.id)] step $($step.stepIndex): unknown stationId '$($step.stationId)'"
        } elseif ($step.stationId -and $step.hasShop -and (-not $stationMap[$step.stationId].hasShop)) {
            Add-Err "idos-routes.json[$($route.id)] step $($step.stepIndex): hasShop is true, but station '$($step.stationId)' hasShop is false"
        }
        if ($step.eventCategory -and (-not $eventCategories.ContainsKey($step.eventCategory))) {
            Add-Err "idos-routes.json[$($route.id)] step $($step.stepIndex): no events exist for category '$($step.eventCategory)'"
        }
        if ($step.branches) {
            foreach ($br in $step.branches) {
                if (-not $stationMap.ContainsKey($br.stationId)) {
                    Add-Err "idos-routes.json[$($route.id)] step $($step.stepIndex) branch: unknown stationId '$($br.stationId)'"
                }
                if ($br.eventCategory -and (-not $eventCategories.ContainsKey($br.eventCategory))) {
                    Add-Err "idos-routes.json[$($route.id)] step $($step.stepIndex) branch: no events exist for category '$($br.eventCategory)'"
                }
            }
        }
        if ($step.fixedEventId -and (-not $eventMap.ContainsKey($step.fixedEventId))) {
            Add-Err "idos-routes.json[$($route.id)] step $($step.stepIndex): unknown fixedEventId '$($step.fixedEventId)'"
        }

        if ($step.kind -in @("move", "switch", "goal")) { $actualMoves++ }
        if ($step.kind -eq "hub_wait") { $actualWaits++ }
        if ($step.hasShop) { $actualShops++ }
        if ($step.hasEvent) { $actualEvents++ }
    }

    if (($actualMoves + $actualWaits) -ne $route.totalSteps) {
        Add-Err "idos-routes.json[$($route.id)]: totalSteps ($($route.totalSteps)) != moves+waits ($($actualMoves + $actualWaits))"
    }
    if ($actualShops -ne $route.shopCount) {
        Add-Err "idos-routes.json[$($route.id)]: shopCount ($($route.shopCount)) != actual ($actualShops)"
    }
    if ($actualEvents -ne $route.eventCount) {
        Add-Err "idos-routes.json[$($route.id)]: eventCount ($($route.eventCount)) != actual ($actualEvents)"
    }

    if ($route.duelPairId) {
        if (-not $pairGroups.ContainsKey($route.duelPairId)) {
            $pairGroups[$route.duelPairId] = New-Object System.Collections.Generic.List[object]
        }
        $pairGroups[$route.duelPairId].Add($route)
    }
}

foreach ($pairKey in $pairGroups.Keys) {
    $group = $pairGroups[$pairKey]
    if ($group.Count -ge 2) {
        $ref = $group[0]
        foreach ($other in $group) {
            if ($other.totalSteps -ne $ref.totalSteps -or $other.shopCount -ne $ref.shopCount -or $other.eventCount -ne $ref.eventCount) {
                Add-Err "Duel pair '$pairKey' mismatch between '$($ref.id)' and '$($other.id)'"
            }
        }
    }
}

# 5. Validate Challenges
$validModes = @("tandem", "shared")
$soloRequiredTypes = @("activity", "sync", "tandem_taboo")
foreach ($entry in $challenges) {
    $c = $entry.Card
    $src = "challenges/$($entry.File)[$($c.id)]"
    Register-Id $c.id $src

    if ($validModes -notcontains $c.mode) {
        Add-Err "$src`: invalid or missing mode '$($c.mode)' (expected tandem|shared)"
    } elseif ($c.mode -eq "tandem") {
        if ($null -eq $c.forCzPlayer -or [string]::IsNullOrWhiteSpace($c.forCzPlayer.prompt) -or [string]::IsNullOrWhiteSpace($c.forCzPlayer.answer)) {
            Add-Err "$src`: tandem card missing valid 'forCzPlayer.prompt' or 'forCzPlayer.answer'"
        }
        if ($null -eq $c.forPlPlayer -or [string]::IsNullOrWhiteSpace($c.forPlPlayer.prompt) -or [string]::IsNullOrWhiteSpace($c.forPlPlayer.answer)) {
            Add-Err "$src`: tandem card missing valid 'forPlPlayer.prompt' or 'forPlPlayer.answer'"
        }
    } else {
        Assert-Bilingual $c.prompt "$src.prompt"
        Assert-Bilingual $c.answerHint "$src.answerHint"
    }

    if ($soloRequiredTypes -contains $c.type) {
        if ($null -eq $c.solo1v1) {
            Add-Err "$src`: $($c.type) card missing required 'solo1v1' variant"
        } else {
            Assert-Bilingual $c.solo1v1.prompt "$src.solo1v1.prompt"
            Assert-Bilingual $c.solo1v1.answerHint "$src.solo1v1.answerHint"
        }
    }

    if ($c.type -eq "clues") {
        if ($null -eq $c.clues -or $c.clues.cz.Count -ne 3 -or $c.clues.pl.Count -ne 3) {
            Add-Err "$src`: clues card must have exactly 3 'cz' and 3 'pl' clues"
        }
    }

    if ($null -ne $c.bonus) {
        Assert-Bilingual $c.bonus.condition "$src.bonus.condition"
        if ($null -eq $c.bonus.reward -or $c.bonus.reward.money -ne 1) {
            Add-Err "$src`: bonus.reward.money must be 1"
        }
    }
}

if ($errors.Count -gt 0) {
    Write-Host "VALIDATION FAILED ($($errors.Count) errors):" -ForegroundColor Red
    $errors | ForEach-Object { Write-Host " - $_" -ForegroundColor Red }
    exit 1
}

Write-Host "VALIDATION PASSED - Errors: 0" -ForegroundColor Green
Write-Host "Items: $($items.Count) | Stations: $($stations.Count) | Routes: $($routes.Count) | Events: $($events.Count) | MiniChallenges: $($miniChallenges.Count) | Challenges: $($challenges.Count)"
exit 0
