# Ported from a private working copy, not re-run after porting. (the plan table of tvset.ps1, rewritten as data)
# The working copy held 9 plans (59 run definitions) built from the player's own folders, options and switches. None of them is
# here. This file keeps only their shape, with neutral names, so plan_runner.ps1 has something to read:
#   Name   the run's folder under bench\
#   Ini    option rows written over the player's options file for this run (the guard puts his file back afterwards)
#   Env    NAME=VALUE switches for this run
#   Game   another build folder for this run (optional; default: plan_runner.ps1 -Game)
#   NoEnv  $true: the player's own env file is not read, the run carries every line it wants (optional)
# The option and switch names below are placeholders: put the ones of the application under test.
@{
    # The design every plan followed after the audit: one warm-up run that is thrown away, then the baseline (a) repeated
    # between the variants (b, c), so drift over the evening shows up as a difference between a1, a2 and a3 before any
    # variant is compared with them. Under 2 fps between the means counts as no difference.
    interleaved = @(
        @{ Name = "x0_warm";     Ini = @{ option_one = 1 }; Env = @() },
        @{ Name = "a1_base";     Ini = @{ option_one = 1 }; Env = @() },
        @{ Name = "b1_variant";  Ini = @{ option_one = 2 }; Env = @() },
        @{ Name = "c1_variant";  Ini = @{ option_one = 1 }; NoEnv = $true; Env = @("EXAMPLE_SWITCH=1") },
        @{ Name = "a2_base";     Ini = @{ option_one = 1 }; Env = @() },
        @{ Name = "b2_variant";  Ini = @{ option_one = 2 }; Env = @() },
        @{ Name = "c2_variant";  Ini = @{ option_one = 1 }; NoEnv = $true; Env = @("EXAMPLE_SWITCH=1") },
        @{ Name = "a3_base";     Ini = @{ option_one = 1 }; Env = @() }
    )
    # Two builds alternated, the first run doubling as the warm-up (its numbers, if anything, on the slow side).
    builds = @(
        @{ Name = "m0_warm";     Game = "C:\path\to\build-new"; Ini = @{ option_one = 1 }; NoEnv = $true; Env = @() },
        @{ Name = "m1_new";      Game = "C:\path\to\build-new"; Ini = @{ option_one = 1 }; NoEnv = $true; Env = @() },
        @{ Name = "r1_old";      Game = "C:\path\to\build-old"; Ini = @{ option_one = 1 }; NoEnv = $true; Env = @() },
        @{ Name = "m2_new";      Game = "C:\path\to\build-new"; Ini = @{ option_one = 1 }; NoEnv = $true; Env = @() },
        @{ Name = "r2_old";      Game = "C:\path\to\build-old"; Ini = @{ option_one = 1 }; NoEnv = $true; Env = @() },
        @{ Name = "m3_new";      Game = "C:\path\to\build-new"; Ini = @{ option_one = 1 }; NoEnv = $true; Env = @() }
    )
}
