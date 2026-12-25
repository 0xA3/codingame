n = int(input())

fibs = [1, 2]
while fibs[-1] < n:
    fibs.append(fibs[-2] + fibs[-1])

for f in reversed(fibs):
    if f <= n:
        print(f, end='+' if f < n else '\n')
        n -= f
