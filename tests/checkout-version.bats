#!/usr/bin/env bats

load test_helper

SCRIPT="$BATS_TEST_DIRNAME/../actions/checkout-version/checkout-version.bash"

run_version() {
    BRANCH_ALIAS="$1" LINE="$2" HEAD_BRANCH="$3" run bash "$SCRIPT"
}

@test "a branch alias key wins" {
    run_version 'dev-5.x-LB' '5.x-LB' 'feature'
    [ "$status" -eq 0 ]
    [ "$output" = 'dev-5.x-LB' ]
}

@test "an N.x line branch installs as N.x-dev" {
    run_version '' '6.x' 'my-change'
    [ "$status" -eq 0 ]
    [ "$output" = '6.x-dev' ]
}

@test "an N.M line branch installs as N.M.x-dev" {
    run_version '' '6.0' 'my-change'
    [ "$status" -eq 0 ]
    [ "$output" = '6.0.x-dev' ]
}

@test "an N.M.x line branch installs as N.M.x-dev" {
    run_version '' '4.6.x' 'my-change'
    [ "$status" -eq 0 ]
    [ "$output" = '4.6.x-dev' ]
}

@test "a longer numeric line branch keeps its positions" {
    run_version '' '1.3.0.x' 'my-change'
    [ "$status" -eq 0 ]
    [ "$output" = '1.3.0.x-dev' ]
}

@test "a v prefix is dropped" {
    run_version '' 'v2.5' 'my-change'
    [ "$status" -eq 0 ]
    [ "$output" = '2.5.x-dev' ]
}

@test "a non-numeric line branch gets dev-<head branch>" {
    run_version '' 'main' 'my-change'
    [ "$status" -eq 0 ]
    [ "$output" = 'dev-my-change' ]
}

@test "an LB line branch is not numeric" {
    run_version '' '6.x-LB' 'my-change'
    [ "$status" -eq 0 ]
    [ "$output" = 'dev-my-change' ]
}

@test "a push to a non-numeric branch uses that branch" {
    run_version '' 'master' ''
    [ "$status" -eq 0 ]
    [ "$output" = 'dev-master' ]
}

@test "no alias and no branch fails" {
    run_version '' '' ''
    [ "$status" -ne 0 ]
}
