import zlib, struct, sys

def read_png(path):
    data = open(path,'rb').read()
    assert data[:8] == b'\x89PNG\r\n\x1a\n'
    pos = 8; idat = b''; w=h=bd=ct=None
    while pos < len(data):
        ln = struct.unpack('>I', data[pos:pos+4])[0]
        typ = data[pos+4:pos+8]
        chunk = data[pos+8:pos+8+ln]
        if typ == b'IHDR':
            w,h,bd,ct,comp,filt,inter = struct.unpack('>IIBBBBB', chunk)
            assert bd==8 and inter==0, (bd,inter)
        elif typ == b'IDAT':
            idat += chunk
        elif typ == b'IEND':
            break
        pos += 12+ln
    raw = zlib.decompress(idat)
    ch = {0:1,2:3,3:1,4:2,6:4}[ct]
    stride = w*ch
    out = bytearray(h*stride)
    prev = bytearray(stride)
    p = 0
    for y in range(h):
        f = raw[p]; p += 1
        line = bytearray(raw[p:p+stride]); p += stride
        if f == 1:
            for i in range(ch, stride): line[i] = (line[i] + line[i-ch]) & 0xFF
        elif f == 2:
            for i in range(stride): line[i] = (line[i] + prev[i]) & 0xFF
        elif f == 3:
            for i in range(stride):
                a = line[i-ch] if i>=ch else 0
                line[i] = (line[i] + ((a + prev[i])>>1)) & 0xFF
        elif f == 4:
            for i in range(stride):
                a = line[i-ch] if i>=ch else 0
                b = prev[i]; c = prev[i-ch] if i>=ch else 0
                pa=abs(b-c); pb=abs(a-c); pc=abs(a+b-2*c)
                pr = a if (pa<=pb and pa<=pc) else (b if pb<=pc else c)
                line[i] = (line[i] + pr) & 0xFF
        out[y*stride:(y+1)*stride] = line
        prev = line
    return w,h,ch,bytes(out)

def write_png(path, w, h, ch, pixels):
    ct = {1:0,2:4,3:2,4:6}[ch]
    raw = bytearray()
    stride = w*ch
    for y in range(h):
        raw.append(0)
        raw += pixels[y*stride:(y+1)*stride]
    def chunk(t, d):
        return struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t+d)&0xffffffff)
    png = b'\x89PNG\r\n\x1a\n'
    png += chunk(b'IHDR', struct.pack('>IIBBBBB', w,h,8,ct,0,0,0))
    png += chunk(b'IDAT', zlib.compress(bytes(raw),6))
    png += chunk(b'IEND', b'')
    open(path,'wb').write(png)

def main():
    src, dst, x0, y0, cw, chh, scale = sys.argv[1], sys.argv[2], *map(int, sys.argv[3:8])
    w,h,ch,px = read_png(src)
    ow, oh = cw*scale, chh*scale
    out = bytearray(ow*oh*ch)
    for y in range(oh):
        sy = y0 + y//scale
        for x in range(ow):
            sx = x0 + x//scale
            si = (sy*w + sx)*ch
            di = (y*ow + x)*ch
            out[di:di+ch] = px[si:si+ch]
    write_png(dst, ow, oh, ch, bytes(out))
    print(f'{src} {w}x{h} -> {dst} {ow}x{oh}')


if __name__ == '__main__':
    main()

