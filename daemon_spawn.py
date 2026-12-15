#!/data/data/com.termux/files/usr/bin/python3
import os
import sys

def daemonize(cmd, log_file, pid_file):
    # First fork
    if os.fork() > 0:
        sys.exit(0)

    os.setsid()

    # Second fork
    if os.fork() > 0:
        sys.exit(0)

    # Detach standard file descriptors
    sys.stdout.flush()
    sys.stderr.flush()

    with open(os.devnull, 'r') as devnull:
        os.dup2(devnull.fileno(), sys.stdin.fileno())

    log_fd = open(log_file, 'a')
    os.dup2(log_fd.fileno(), sys.stdout.fileno())
    os.dup2(log_fd.fileno(), sys.stderr.fileno())

    with open(pid_file, 'w') as f:
        f.write(str(os.getpid()))

    os.environ["SSL_CERT_FILE"] = "/data/data/com.termux/files/usr/etc/tls/cert.pem"
    os.environ["SSL_CERT_DIR"] = "/data/data/com.termux/files/usr/etc/tls"

    try:
        os.execvp(cmd[0], cmd)
    except Exception as e:
        sys.stderr.write(f"Failed to exec {cmd}: {e}\n")
        sys.exit(1)

if __name__ == '__main__':
    if len(sys.argv) < 4:
        print("Usage: daemon_spawn.py <pid_file> <log_file> <cmd...>")
        sys.exit(1)
    pid_file = sys.argv[1]
    log_file = sys.argv[2]
    cmd = sys.argv[3:]
    daemonize(cmd, log_file, pid_file)
