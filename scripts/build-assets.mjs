import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
const output = 'Bookshelf/Resources/Assets.xcassets/AppIcon.appiconset';
fs.mkdirSync(output, {recursive:true});
const crcTable = Array.from({length:256}, (_, n) => { for(let k=0;k<8;k++)n=(n&1)?0xedb88320^(n>>>1):n>>>1; return n>>>0; });
function crc(b) { let c=0xffffffff; for(const n of b)c=crcTable[(c^n)&255]^(c>>>8);return(c^0xffffffff)>>>0; }
function chunk(type, data) { const t=Buffer.from(type), n=Buffer.alloc(4), c=Buffer.alloc(4);n.writeUInt32BE(data.length);c.writeUInt32BE(crc(Buffer.concat([t,data])));return Buffer.concat([n,t,data,c]); }
function icon(size) {
  const raw=Buffer.alloc((size*3+1)*size);
  const rects=[
    [208,263,128,465,13,[112,132,94]], [363,190,128,538,13,[179,125,88]],
    [518,300,126,428,13,[103,134,141]], [668,225,118,503,13,[147,132,108]],
    [155,740,714,46,12,[187,155,116]], [155,804,714,18,8,[219,202,177]],
    [236,312,72,8,3,[216,220,196]], [391,245,72,8,3,[239,214,184]],
    [546,349,70,8,3,[212,230,226]], [693,276,68,8,3,[229,220,199]],
  ];
  for(let y=0;y<size;y++)for(let x=0;x<size;x++) {
    const px=(x+.5)*1024/size,py=(y+.5)*1024/size;let color=[250,246,239];
    for(const [rx,ry,rw,rh,r,c]of rects) {
      const dx=Math.max(rx+r-px,0,px-(rx+rw-r)),dy=Math.max(ry+r-py,0,py-(ry+rh-r));
      if(px>=rx&&px<=rx+rw&&py>=ry&&py<=ry+rh&&dx*dx+dy*dy<=r*r)color=c;
    }
    const offset=y*(size*3+1)+1+x*3;raw[offset]=color[0];raw[offset+1]=color[1];raw[offset+2]=color[2];
  }
  const header=Buffer.alloc(13);header.writeUInt32BE(size,0);header.writeUInt32BE(size,4);header[8]=8;header[9]=2;
  return Buffer.concat([Buffer.from([137,80,78,71,13,10,26,10]),chunk('IHDR',header),chunk('IDAT',zlib.deflateSync(raw)),chunk('IEND',Buffer.alloc(0))]);
}
const images=[];
for(const [point,scale]of [[20,2],[20,3],[29,2],[29,3],[40,2],[40,3],[60,2],[60,3]]) {
  const px=point*scale,filename=`icon-${px}.png`;fs.writeFileSync(path.join(output,filename),icon(px));
  images.push({idiom:'iphone',size:`${point}x${point}`,scale:`${scale}x`,filename});
}
fs.writeFileSync(path.join(output,'icon-1024.png'),icon(1024));
images.push({idiom:'ios-marketing',size:'1024x1024',scale:'1x',filename:'icon-1024.png'});
fs.writeFileSync(path.join(output,'Contents.json'),JSON.stringify({images,info:{author:'xcode',version:1}},null,2)+'\n');
console.log('Generated opaque AppIcon images.');
