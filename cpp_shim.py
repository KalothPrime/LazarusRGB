import sys
if len(sys.argv) > 1:
    with open(sys.argv[1], encoding='utf-8', errors='replace') as f:
        sys.stdout.write(f.read())
else:
    sys.stdout.write(sys.stdin.read())
