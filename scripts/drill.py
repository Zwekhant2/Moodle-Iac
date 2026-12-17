"""Exercise the actual archive job with local files and a simulated S3 sink."""
from pathlib import Path
import subprocess
import tempfile
import tarfile

source = next(Path('.').glob('task07*/main.yaml')).read_text()
body = source.split("<<'SCRIPT'\n")[1].split('\n            SCRIPT')[0]
with tempfile.TemporaryDirectory() as work:
    root = Path(work)
    sample = root / 'data/filedir/aa/example'
    sample.parent.mkdir(parents=True)
    sample.write_bytes(b'Course handout\n')
    archive = root / 'backup.tar.gz'
    job = body.replace('/mnt/shared', work).replace('mountpoint -q', 'test -d')
    job = job.replace('/usr/local/bin/aws s3 cp', 'sink').replace('${Bucket}', 'sample').replace('${AWS::Region}', 'eu-north-1')
    for failure in [True, False, False]:
        # A failed upload must be retryable. After success another node must skip.
        sink = 'cat >/dev/null && return 1' if failure else f'test ! -e "{archive}" && cat >"{archive}"'
        result = subprocess.run(['bash'], input='sink() { ' + sink + '; }\n' + job, text=True)
        assert bool(result.returncode) == failure
        assert bool(list(root.glob('archive-*'))) != failure
    with tarfile.open(archive) as backup:
        backup.extractall(root / 'restored', filter='data')
    assert (root / 'restored/filedir/aa/example').read_bytes() == sample.read_bytes()
print('File archive failure, retry, duplicate suppression and restore passed')
