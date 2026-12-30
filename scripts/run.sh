set -euo pipefail
: >build/summary.txt
for model in net obj/Vtb rtl; do
    for test in 0 1 2 3 4; do
        "build/$model" +case="$test" >build/out.log || { cat build/out.log; exit 1; }
        grep '^PASS' build/out.log | sed "s|^|$model |" | tee -a build/summary.txt
        if [[ $test == 0 ]]; then
            if [[ $model == net ]]; then
                cp build/trace.txt build/baseline.txt
            else
                diff -u build/baseline.txt build/trace.txt
            fi
        fi
    done
done
# A changed expected register value must be rejected at the first retirement.
cp build/retire.hex build/reference.hex
trap 'cp build/reference.hex build/retire.hex' EXIT
sed -i '1s/.$/6/' build/retire.hex
if build/rtl +case=1 >build/negative.log 2>&1; then
    echo 'corrupt oracle was accepted' >&2
    exit 1
fi
grep -Eq 'retirement +0 pc=' build/negative.log
echo 'DETECTED changed register value at retirement 0' | tee -a build/summary.txt
