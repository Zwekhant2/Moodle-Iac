"""Time local validation of a fixed template set. No network or AWS account."""
import statistics
import subprocess
import time

samples = []
for _ in range(10):
    start = time.perf_counter()
    subprocess.run(['bash', 'scripts/check.sh'], check=True, stdout=subprocess.DEVNULL)
    samples.append(time.perf_counter() - start)
print(f'10 offline validation runs, median {statistics.median(samples):.2f}s, max {max(samples):.2f}s')
