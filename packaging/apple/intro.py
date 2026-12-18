"""Render the MPGC.TV ident on macOS. Run from repo root with Python, Pillow, numpy, opencv and ffmpeg."""
import math, sys, subprocess, re
from pathlib import Path
import cv2 as cv
import numpy as np
from PIL import Image,ImageDraw,ImageFont
cv.setNumThreads(3)
out=Path(__file__).parent
preview='--preview' in sys.argv
W,H=(960,400) if preview else (1920,800)
k=W/1920
x=(np.arange(W,dtype=np.float32)[None,:]-W/2)/k
y=(np.arange(H,dtype=np.float32)[:,None]-H/2)/k
def ramp(v):return np.clip(v,0,1)
def smooth(v):
    q=ramp(v)
    return q*q*(3-2*q)
def bell(v):return np.exp(-v*v)
def plane(m):return m[...,None]
def rgb(*v):return np.array(v,np.float32)
def contours():
    # Resolve the original app icon Beziers at subpixel precision.
    pts=[]
    for row in Path('packaging/tvos/Icon.swift').read_text().splitlines():
        if 'mark.' not in row or not 'CGPoint' in row:continue
        vs=np.array(re.findall(r'CGPoint\(x:(\d+),y:(\d+)\)',row),np.float32)
        if len(vs)==1:pts.append(vs[0]);continue
        a=pts[-1]
        for t in np.linspace(0,1,80):
            z=1-t
            if len(vs)==2:pts.append(z*z*a+2*z*t*vs[1]+t*t*vs[0])
            else:pts.append(z**3*a+3*z*z*t*vs[1]+3*z*t*t*vs[2]+t**3*vs[0])
    mask=np.zeros((1600,1600),np.uint8)
    cv.fillPoly(mask,[np.int32((np.array(pts)-[670,384])*[3,-3]+800)],255,lineType=cv.LINE_AA)
    return mask
mark=contours()
font=ImageFont.truetype('/System/Library/Fonts/Avenir Next.ttc',600,index=8)
word=Image.new('L',(3600,800))
d=ImageDraw.Draw(word)
pen=80
for char in 'MPGC.TV':
    d.text((pen,660),char,font=font,fill=255,anchor='ls')
    pen+=font.getlength(char)+ (19 if char=='T' else -13)
word=np.asarray(word.crop(word.getbbox()))
def sample(src,u,v,scale):
    h,w=src.shape
    a,b=np.broadcast_arrays(u*scale+w/2,v*scale+h/2)
    return cv.remap(src,a.astype('f'),b.astype('f'),cv.INTER_LINEAR,borderMode=cv.BORDER_CONSTANT).astype('f')/255
def frame(t):
    # A travelling stretch passes through the word from left to right.
    enter=smooth((t-.05-.12*(x/1100+.5))/.39)
    sweep=smooth((t-.86-.20*(x/1100+.5))/.39)

    grow=1.04-.055*smooth(t/.90)
    w=sample(word,(x+(1-enter)*210-530*sweep)/(grow+1.9*sweep),
             y/(.06+.94*enter)/(.012+.988*(1-sweep)**1.6),word.shape[1]/1080.)
    w*=enter*(1-smooth((sweep-.78)/.22))
    # A slanted leading edge unfolds the ribbon from a thin horizontal line.
    r=smooth((t-1.25-.09*x/360)/.54)
    a=1+.07*(1-smooth((t-1.72)/.58))
    m=sample(mark,(x+380*(1-r)**2)/(a+3*(1-r)**3),
             y/(.013+.987*(1-(1-r)**2))/a,3.38)
    m*=smooth(r/.16)
    alpha=np.maximum(w,m)
    edge=alpha-cv.erode(alpha,np.ones((3,3),np.uint8))
    # Polished silver with a moving cool specular highlight.
    slope=x+.56*y
    shine=bell((slope-(-960+1900*t/.93))/132)+bell((slope-(-560+1120*(t-1.42)/.76))/82)
    grade=ramp(.90-.00061*y+.11*shine-.19*bell((slope-110)/160)*m)
    col=plane(alpha*grade)*rgb(250,252,255)
    col+=plane((edge*.75+shine*.45)*alpha)*rgb(130,185,248)
    glow=cv.resize(cv.GaussianBlur(cv.resize(alpha,(W//8,H//8)),(0,0),6*k),(W,H))
    col+=plane(glow*(.17+.28*shine))*rgb(94,147,255)
    # Silk-thin cyan and violet strands converge on the nose of the mark.
    pulse=bell((t-1.31)/.215)
    head=720*(t-1.28)
    field=bell((x-head)/650)
    col+=plane(pulse*field*bell(y/85))*rgb(26,42,110)
    for i in range(-5,6):
        strand=i*(2.4+.006*abs(x-head)) + 12*np.sin(.004*x+t*6+i*.25)*i/6
        line=bell((y-strand)/(1.1+.36*abs(i)))
        col+=plane(line*pulse*field)* (rgb(80,169,255) if i<0 else rgb(131,100,255))
    flare=bell((x-head)/410)*bell(y/6)+.6*bell((x-head)/164)*bell(y/24)
    col+=plane(pulse*flare)*rgb(255,255,255)
    # Motion blur follows the stretch only, leaving both held poses crisp.
    if pulse>.02:
        col=col*(1-.53*pulse)+cv.blur(col,(max(1,int(174*k*pulse)),1))*(.53*pulse)
    col*=plane(smooth((960-abs(x))/180)*smooth((400-abs(y))/120))
    return np.clip(col,0,255).astype('uint8')
if preview:
    shots=[frame(t) for t in (.26,.69,1.05,1.18,1.29,1.42,1.57,1.74,2.1,2.36)]
    Image.fromarray(cv.resize(np.vstack([np.hstack(shots[i:i+2]) for i in range(0,len(shots),2)]),(960,1000))).save('build/ident.png')
else:
    pipe=subprocess.Popen(['ffmpeg','-loglevel','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s',f'{W}x{H}','-r','60','-i','-','-an','-vcodec','libx264','-preset','fast','-crf','15','-pix_fmt','yuv420p','-movflags','+faststart',str(out/'Intro.mp4')],stdin=subprocess.PIPE)
    for n in range(144): pipe.stdin.write(frame(n/60).tobytes())
    pipe.stdin.close()
    if pipe.wait():raise SystemExit('ffmpeg failed')
    Image.fromarray(frame(2.4)).save(out/'Intro.png')
