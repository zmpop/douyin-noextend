import sys, zlib, struct
sys.path.insert(0,'.')
from pngcrop import read_png

path, y0, y1, thr = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4])
w,h,ch,px = read_png(path)
cols=[]
for x in range(w):
    hit=0
    for y in range(y0,y1):
        i=(y*w+x)*ch
        r,g,b = px[i],px[i+1],px[i+2]
        if r+g+b > thr: hit+=1
    cols.append(hit>0)
runs=[]; s=None
for x,v in enumerate(cols):
    if v and s is None: s=x
    elif not v and s is not None:
        runs.append((s,x-1)); s=None
if s is not None: runs.append((s,w-1))
runs=[r for r in runs if r[1]-r[0]>=4]
for a,b in runs:
    print(f'x=[{a},{b}] 宽={b-a+1} 中心={(a+b)//2}')
