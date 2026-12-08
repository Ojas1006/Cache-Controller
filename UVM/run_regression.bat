@echo off
REM UVM regression + functional coverage for cache_controller_top (Vivado xsim)
REM Roadmap item 6.
REM
REM Run from a Vivado command prompt (or after calling settings64.bat), inside
REM the UVM folder:   run_regression.bat
REM
REM Output:  logs\seed_*.log   one log per run
REM          regression_summary.txt   pass/fail per run
REM          cov_report\              merged functional coverage report (HTML + text)

setlocal enabledelayedexpansion
cd /d "%~dp0"
if exist xsim.dir rmdir /s /q xsim.dir
if exist covdb rmdir /s /q covdb
if exist covdb_merged rmdir /s /q covdb_merged
if exist cov_report rmdir /s /q cov_report
if not exist logs mkdir logs

echo ==== Compile ====
call xvlog ../address_decoder.v ../l1_cache.v ../l2_cache.v ../lru.v ../main_memory.v ../cache_fsm.v ../cache_controller_top.v > logs\compile.log 2>&1 || goto :compile_fail
call xvlog -sv -L uvm cc_if.sv cc_pkg.sv cc_coverage.sv cc_uvm_top.sv >> logs\compile.log 2>&1 || goto :compile_fail
call xelab cc_uvm_top -L uvm -timescale 1ns/1ps -relax -s cc_sim >> logs\compile.log 2>&1 || goto :compile_fail

echo run  seed  plusargs                 result > regression_summary.txt
set FAILS=0

REM name | seed | extra plusargs
call :run base1   1  ""
call :run base2   2  ""
call :run base3   3  ""
call :run base4   4  ""
call :run base5   5  ""
call :run alias   6  "-testplusarg CC_ALIAS=1"
call :run wr80    7  "-testplusarg CC_WR_PCT=80"
call :run rd80    8  "-testplusarg CC_WR_PCT=20"

echo ==== Coverage report ====
REM xsim stores each run under covdb\xsim.covdb\<run name>
call xcrg -dir covdb/xsim.covdb -merge_dir covdb_merged -merge_db_name merged -report_format all -report_dir cov_report > logs\xcrg.log 2>&1
if errorlevel 1 echo xcrg failed - see logs\xcrg.log

type regression_summary.txt
if %FAILS%==0 (echo REGRESSION PASSED) else (echo REGRESSION FAILED: %FAILS% run^(s^))
exit /b %FAILS%

:run
set NAME=%1
set SEED=%2
set EXTRA=%~3
echo ==== Run %NAME% (seed %SEED%) ====
REM Options go in a file: cmd splits arguments at "=", so CC_NUM=5000 on the
REM command line reaches xsim as two words ("Expected a switch but found 5...").
> logs\args_%NAME%.txt echo -runall -sv_seed %SEED% -testplusarg CC_NUM=5000 %EXTRA% -cov_db_dir covdb -cov_db_name %NAME% -log logs/seed_%NAME%.log
call xsim cc_sim -f logs\args_%NAME%.txt > logs\console_%NAME%.txt 2>&1
REM A run passes only if the log exists and UVM reports zero errors and zero fatals.
if not exist logs\seed_%NAME%.log (
  echo %NAME%  %SEED%  %EXTRA%  FAIL - xsim did not run, see logs\console_%NAME%.txt >> regression_summary.txt
  set /a FAILS+=1
  exit /b 0
)
findstr /c:"UVM_ERROR :    0" logs\seed_%NAME%.log > nul && findstr /c:"UVM_FATAL :    0" logs\seed_%NAME%.log > nul
if errorlevel 1 (
  echo %NAME%  %SEED%  %EXTRA%  FAIL >> regression_summary.txt
  set /a FAILS+=1
) else (
  echo %NAME%  %SEED%  %EXTRA%  PASS >> regression_summary.txt
)
exit /b 0

:compile_fail
echo Compile/elaborate failed - see logs\compile.log
exit /b 1
