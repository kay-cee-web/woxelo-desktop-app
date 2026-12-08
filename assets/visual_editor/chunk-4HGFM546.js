import"./chunk-SQE76S5B.js";var Je=Object.defineProperty,qe=(e,t)=>{for(var r in t)Je(e,r,{get:t[r],enumerable:!0})},je={};qe(je,{analyzeMetafile:()=>gt,analyzeMetafileSync:()=>bt,build:()=>ft,buildSync:()=>pt,context:()=>dt,default:()=>Et,formatMessages:()=>mt,formatMessagesSync:()=>yt,initialize:()=>xt,stop:()=>vt,transform:()=>ht,transformSync:()=>wt,version:()=>ut});function Oe(e){let t=c=>{if(c===null)r.write8(0);else if(typeof c=="boolean")r.write8(1),r.write8(+c);else if(typeof c=="number")r.write8(2),r.write32(c|0);else if(typeof c=="string")r.write8(3),r.write(ee(c));else if(c instanceof Uint8Array)r.write8(4),r.write(c);else if(c instanceof Array){r.write8(5),r.write32(c.length);for(let p of c)t(p)}else{let p=Object.keys(c);r.write8(6),r.write32(p.length);for(let h of p)r.write(ee(h)),t(c[h])}},r=new De;return r.write32(0),r.write32(e.id<<1|+!e.isRequest),t(e.value),Te(r.buf,r.len-4,0),r.buf.subarray(0,r.len)}function Ye(e){let t=()=>{switch(r.read8()){case 0:return null;case 1:return!!r.read8();case 2:return r.read32();case 3:return fe(r.read());case 4:return r.read();case 5:{let u=r.read32(),x=[];for(let l=0;l<u;l++)x.push(t());return x}case 6:{let u=r.read32(),x={};for(let l=0;l<u;l++)x[fe(r.read())]=t();return x}default:throw new Error("Invalid packet")}},r=new De(e),c=r.read32(),p=(c&1)===0;c>>>=1;let h=t();if(r.ptr!==e.length)throw new Error("Invalid packet");return{id:c,isRequest:p,value:h}}var De=class{constructor(e=new Uint8Array(1024)){this.buf=e,this.len=0,this.ptr=0}_write(e){if(this.len+e>this.buf.length){let t=new Uint8Array((this.len+e)*2);t.set(this.buf),this.buf=t}return this.len+=e,this.len-e}write8(e){let t=this._write(1);this.buf[t]=e}write32(e){let t=this._write(4);Te(this.buf,e,t)}write(e){let t=this._write(4+e.length);Te(this.buf,e.length,t),this.buf.set(e,t+4)}_read(e){if(this.ptr+e>this.buf.length)throw new Error("Invalid packet");return this.ptr+=e,this.ptr-e}read8(){return this.buf[this._read(1)]}read32(){return Re(this.buf,this._read(4))}read(){let e=this.read32(),t=new Uint8Array(e),r=this._read(t.length);return t.set(this.buf.subarray(r,r+e)),t}},ee,fe,$e;if(typeof TextEncoder<"u"&&typeof TextDecoder<"u"){let e=new TextEncoder,t=new TextDecoder;ee=r=>e.encode(r),fe=r=>t.decode(r),$e='new TextEncoder().encode("")'}else if(typeof Buffer<"u")ee=e=>Buffer.from(e),fe=e=>{let{buffer:t,byteOffset:r,byteLength:c}=e;return Buffer.from(t,r,c).toString()},$e='Buffer.from("")';else throw new Error("No UTF-8 codec found");if(!(ee("")instanceof Uint8Array))throw new Error(`Invariant violation: "${$e} instanceof Uint8Array" is incorrectly false

This indicates that your JavaScript environment is broken. You cannot use
esbuild in this environment because esbuild relies on this invariant. This
is not a problem with esbuild. You need to fix your environment instead.
`);function Re(e,t){return(e[t++]|e[t++]<<8|e[t++]<<16|e[t++]<<24)>>>0}function Te(e,t,r){e[r++]=t,e[r++]=t>>8,e[r++]=t>>16,e[r++]=t>>24}var ie=String.fromCharCode;function Z(e,t,r){let c=e[t],p=1,h=0;for(let u=0;u<t;u++)e[u]===10?(p++,h=0):h++;throw new SyntaxError(r||(t===e.length?"Unexpected end of input while parsing JSON":c>=32&&c<=126?`Unexpected character ${ie(c)} in JSON at position ${t} (line ${p}, column ${h})`:`Unexpected byte 0x${c.toString(16)} in JSON at position ${t} (line ${p}, column ${h})`))}function He(e){if(!(e instanceof Uint8Array))throw new Error("JSON input must be a Uint8Array");let t=[],r=[],c=[],p=e.length,h=null,u=0,x,l=0;for(;l<p;){let b=e[l++];if(b<=32)continue;let v;switch(u===2&&h===null&&b!==34&&b!==125&&Z(e,--l),b){case 116:{(e[l++]!==114||e[l++]!==117||e[l++]!==101)&&Z(e,--l),v=!0;break}case 102:{(e[l++]!==97||e[l++]!==108||e[l++]!==115||e[l++]!==101)&&Z(e,--l),v=!1;break}case 110:{(e[l++]!==117||e[l++]!==108||e[l++]!==108)&&Z(e,--l),v=null;break}case 45:case 46:case 48:case 49:case 50:case 51:case 52:case 53:case 54:case 55:case 56:case 57:{let _=l;for(v=ie(b),b=e[l];;){switch(b){case 43:case 45:case 46:case 48:case 49:case 50:case 51:case 52:case 53:case 54:case 55:case 56:case 57:case 101:case 69:{v+=ie(b),b=e[++l];continue}}break}v=+v,isNaN(v)&&Z(e,--_,"Invalid number");break}case 34:{for(v="";l>=p&&Z(e,p),b=e[l++],b!==34;)if(b===92)switch(e[l++]){case 34:v+='"';break;case 47:v+="/";break;case 92:v+="\\";break;case 98:v+="\b";break;case 102:v+="\f";break;case 110:v+=`
`;break;case 114:v+="\r";break;case 116:v+="	";break;case 117:{let _=0;for(let M=0;M<4;M++)b=e[l++],_<<=4,b>=48&&b<=57?_|=b-48:b>=97&&b<=102?_|=b+-87:b>=65&&b<=70?_|=b+-55:Z(e,--l);v+=ie(_);break}default:Z(e,--l);break}else if(b<=127)v+=ie(b);else if((b&224)===192)v+=ie((b&31)<<6|e[l++]&63);else if((b&240)===224)v+=ie((b&15)<<12|(e[l++]&63)<<6|e[l++]&63);else if((b&248)==240){let _=(b&7)<<18|(e[l++]&63)<<12|(e[l++]&63)<<6|e[l++]&63;_>65535&&(_-=65536,v+=ie(_>>10&1023|55296),_=56320|_&1023),v+=ie(_)}v[0];break}case 91:{v=[],t.push(h),r.push(x),c.push(u),h=null,x=v,u=1;continue}case 123:{v={},t.push(h),r.push(x),c.push(u),h=null,x=v,u=2;continue}case 93:{u!==1&&Z(e,--l),v=x,h=t.pop(),x=r.pop(),u=c.pop();break}case 125:{u!==2&&Z(e,--l),v=x,h=t.pop(),x=r.pop(),u=c.pop();break}default:Z(e,--l)}for(b=e[l];b<=32;)b=e[++l];switch(u){case 0:{if(l===p)return v;break}case 1:{if(x.push(v),b===44){l++;continue}if(b===93)continue;break}case 2:{if(h===null){if(h=v,b===58){l++;continue}}else{if(x[h]=v,h=null,b===44){l++;continue}if(b===125)continue}break}}break}Z(e,l)}var J=JSON.stringify,Pe="warning",Ce="silent";function he(e,t){let r=[];for(let c of e){if(Y(c,t),c.indexOf(",")>=0)throw new Error(`Invalid ${t}: ${c}`);r.push(c)}return r.join(",")}var ve=()=>null,W=e=>typeof e=="boolean"?null:"a boolean",P=e=>typeof e=="string"?null:"a string",xe=e=>e instanceof RegExp?null:"a RegExp object",ue=e=>typeof e=="number"&&e===(e|0)?null:"an integer",Qe=e=>typeof e=="number"&&e===(e|0)&&e>=0&&e<=65535?null:"a valid port number",Ie=e=>typeof e=="function"?null:"a function",le=e=>Array.isArray(e)?null:"an array",H=e=>Array.isArray(e)&&e.every(t=>typeof t=="string")?null:"an array of strings",Q=e=>typeof e=="object"&&e!==null&&!Array.isArray(e)?null:"an object",Xe=e=>typeof e=="object"&&e!==null?null:"an array or an object",Ke=e=>e instanceof WebAssembly.Module?null:"a WebAssembly.Module",Ae=e=>typeof e=="object"&&!Array.isArray(e)?null:"an object or null",Me=e=>typeof e=="string"||typeof e=="boolean"?null:"a string or a boolean",Ze=e=>typeof e=="string"||typeof e=="object"&&e!==null&&!Array.isArray(e)?null:"a string or an object",Ne=e=>typeof e=="string"||Array.isArray(e)&&e.every(t=>typeof t=="string")?null:"a string or an array of strings",Fe=e=>typeof e=="string"||e instanceof Uint8Array?null:"a string or a Uint8Array",et=e=>typeof e=="string"||e instanceof URL?null:"a string or a URL";function i(e,t,r,c){let p=e[r];if(t[r+""]=!0,p===void 0)return;let h=c(p);if(h!==null)throw new Error(`${J(r)} must be ${h}`);return p}function G(e,t,r){for(let c in e)if(!(c in t))throw new Error(`Invalid option ${r}: ${J(c)}`)}function tt(e){let t=Object.create(null),r=i(e,t,"wasmURL",et),c=i(e,t,"wasmModule",Ke),p=i(e,t,"worker",W);return G(e,t,"in initialize() call"),{wasmURL:r,wasmModule:c,worker:p}}function Ve(e){let t;if(e!==void 0){t=Object.create(null);for(let r in e){let c=e[r];if(typeof c=="string"||c===!1)t[r]=c;else throw new Error(`Expected ${J(r)} in mangle cache to map to either a string or false`)}}return t}function Se(e,t,r,c,p){let h=i(t,r,"color",W),u=i(t,r,"logLevel",P),x=i(t,r,"logLimit",ue),l=i(t,r,"logStyle",P);h!==void 0?e.push(`--color=${h}`):c&&e.push("--color=true"),e.push(`--log-level=${u||p}`),e.push(`--log-limit=${x||0}`),l&&e.push(`--log-style=${l}`)}function Y(e,t,r){if(typeof e!="string")throw new Error(`Expected value for ${t}${r!==void 0?" "+J(r):""} to be a string, got ${typeof e} instead`);return e}function Be(e,t,r){let c=i(t,r,"legalComments",P),p=i(t,r,"sourceRoot",P),h=i(t,r,"sourcesContent",W),u=i(t,r,"target",Ne),x=i(t,r,"format",P),l=i(t,r,"globalName",P),b=i(t,r,"mangleProps",xe),v=i(t,r,"reserveProps",xe),_=i(t,r,"mangleQuoted",W),M=i(t,r,"minify",W),R=i(t,r,"minifySyntax",W),N=i(t,r,"minifyWhitespace",W),U=i(t,r,"minifyIdentifiers",W),D=i(t,r,"lineLimit",ue),$=i(t,r,"drop",H),B=i(t,r,"dropLabels",H),j=i(t,r,"charset",P),m=i(t,r,"treeShaking",W),o=i(t,r,"ignoreAnnotations",W),s=i(t,r,"jsx",P),f=i(t,r,"jsxFactory",P),w=i(t,r,"jsxFragment",P),O=i(t,r,"jsxImportSource",P),T=i(t,r,"jsxDev",W),d=i(t,r,"jsxSideEffects",W),g=i(t,r,"define",Q),S=i(t,r,"logOverride",Q),n=i(t,r,"supported",Q),a=i(t,r,"pure",H),y=i(t,r,"keepNames",W),k=i(t,r,"platform",P),A=i(t,r,"tsconfigRaw",Ze),L=i(t,r,"absPaths",H);if(c&&e.push(`--legal-comments=${c}`),p!==void 0&&e.push(`--source-root=${p}`),h!==void 0&&e.push(`--sources-content=${h}`),u&&e.push(`--target=${he(Array.isArray(u)?u:[u],"target")}`),x&&e.push(`--format=${x}`),l&&e.push(`--global-name=${l}`),k&&e.push(`--platform=${k}`),A&&e.push(`--tsconfig-raw=${typeof A=="string"?A:JSON.stringify(A)}`),M&&e.push("--minify"),R&&e.push("--minify-syntax"),N&&e.push("--minify-whitespace"),U&&e.push("--minify-identifiers"),D&&e.push(`--line-limit=${D}`),j&&e.push(`--charset=${j}`),m!==void 0&&e.push(`--tree-shaking=${m}`),o&&e.push("--ignore-annotations"),$)for(let E of $)e.push(`--drop:${Y(E,"drop")}`);if(B&&e.push(`--drop-labels=${he(B,"drop label")}`),L&&e.push(`--abs-paths=${he(L,"abs paths")}`),b&&e.push(`--mangle-props=${ke(b)}`),v&&e.push(`--reserve-props=${ke(v)}`),_!==void 0&&e.push(`--mangle-quoted=${_}`),s&&e.push(`--jsx=${s}`),f&&e.push(`--jsx-factory=${f}`),w&&e.push(`--jsx-fragment=${w}`),O&&e.push(`--jsx-import-source=${O}`),T&&e.push("--jsx-dev"),d&&e.push("--jsx-side-effects"),g)for(let E in g){if(E.indexOf("=")>=0)throw new Error(`Invalid define: ${E}`);e.push(`--define:${E}=${Y(g[E],"define",E)}`)}if(S)for(let E in S){if(E.indexOf("=")>=0)throw new Error(`Invalid log override: ${E}`);e.push(`--log-override:${E}=${Y(S[E],"log override",E)}`)}if(n)for(let E in n){if(E.indexOf("=")>=0)throw new Error(`Invalid supported: ${E}`);let V=n[E];if(typeof V!="boolean")throw new Error(`Expected value for supported ${J(E)} to be a boolean, got ${typeof V} instead`);e.push(`--supported:${E}=${V}`)}if(a)for(let E of a)e.push(`--pure:${Y(E,"pure")}`);y&&e.push("--keep-names")}function nt(e,t,r,c,p){var h;let u=[],x=[],l=Object.create(null),b=null,v=null;Se(u,t,l,r,c),Be(u,t,l);let _=i(t,l,"sourcemap",Me),M=i(t,l,"bundle",W),R=i(t,l,"splitting",W),N=i(t,l,"preserveSymlinks",W),U=i(t,l,"metafile",W),D=i(t,l,"outfile",P),$=i(t,l,"outdir",P),B=i(t,l,"outbase",P),j=i(t,l,"tsconfig",P),m=i(t,l,"resolveExtensions",H),o=i(t,l,"nodePaths",H),s=i(t,l,"mainFields",H),f=i(t,l,"conditions",H),w=i(t,l,"external",H),O=i(t,l,"packages",P),T=i(t,l,"alias",Q),d=i(t,l,"loader",Q),g=i(t,l,"outExtension",Q),S=i(t,l,"publicPath",P),n=i(t,l,"entryNames",P),a=i(t,l,"chunkNames",P),y=i(t,l,"assetNames",P),k=i(t,l,"inject",H),A=i(t,l,"banner",Q),L=i(t,l,"footer",Q),E=i(t,l,"entryPoints",Xe),V=i(t,l,"absWorkingDir",P),F=i(t,l,"stdin",Q),I=(h=i(t,l,"write",W))!=null?h:p,q=i(t,l,"allowOverwrite",W),z=i(t,l,"mangleCache",Q);if(l.plugins=!0,G(t,l,`in ${e}() call`),_&&u.push(`--sourcemap${_===!0?"":`=${_}`}`),M&&u.push("--bundle"),q&&u.push("--allow-overwrite"),R&&u.push("--splitting"),N&&u.push("--preserve-symlinks"),U&&u.push("--metafile"),D&&u.push(`--outfile=${D}`),$&&u.push(`--outdir=${$}`),B&&u.push(`--outbase=${B}`),j&&u.push(`--tsconfig=${j}`),O&&u.push(`--packages=${O}`),m&&u.push(`--resolve-extensions=${he(m,"resolve extension")}`),S&&u.push(`--public-path=${S}`),n&&u.push(`--entry-names=${n}`),a&&u.push(`--chunk-names=${a}`),y&&u.push(`--asset-names=${y}`),s&&u.push(`--main-fields=${he(s,"main field")}`),f&&u.push(`--conditions=${he(f,"condition")}`),w)for(let C of w)u.push(`--external:${Y(C,"external")}`);if(T)for(let C in T){if(C.indexOf("=")>=0)throw new Error(`Invalid package name in alias: ${C}`);u.push(`--alias:${C}=${Y(T[C],"alias",C)}`)}if(A)for(let C in A){if(C.indexOf("=")>=0)throw new Error(`Invalid banner file type: ${C}`);u.push(`--banner:${C}=${Y(A[C],"banner",C)}`)}if(L)for(let C in L){if(C.indexOf("=")>=0)throw new Error(`Invalid footer file type: ${C}`);u.push(`--footer:${C}=${Y(L[C],"footer",C)}`)}if(k)for(let C of k)u.push(`--inject:${Y(C,"inject")}`);if(d)for(let C in d){if(C.indexOf("=")>=0)throw new Error(`Invalid loader extension: ${C}`);u.push(`--loader:${C}=${Y(d[C],"loader",C)}`)}if(g)for(let C in g){if(C.indexOf("=")>=0)throw new Error(`Invalid out extension: ${C}`);u.push(`--out-extension:${C}=${Y(g[C],"out extension",C)}`)}if(E)if(Array.isArray(E))for(let C=0,re=E.length;C<re;C++){let X=E[C];if(typeof X=="object"&&X!==null){let te=Object.create(null),se=i(X,te,"in",P),K=i(X,te,"out",P);if(G(X,te,"in entry point at index "+C),se===void 0)throw new Error('Missing property "in" for entry point at index '+C);if(K===void 0)throw new Error('Missing property "out" for entry point at index '+C);x.push([K,se])}else x.push(["",Y(X,"entry point at index "+C)])}else for(let C in E)x.push([C,Y(E[C],"entry point",C)]);if(F){let C=Object.create(null),re=i(F,C,"contents",Fe),X=i(F,C,"resolveDir",P),te=i(F,C,"sourcefile",P),se=i(F,C,"loader",P);G(F,C,'in "stdin" object'),te&&u.push(`--sourcefile=${te}`),se&&u.push(`--loader=${se}`),X&&(v=X),typeof re=="string"?b=ee(re):re instanceof Uint8Array&&(b=re)}let ne=[];if(o)for(let C of o)C+="",ne.push(C);return{entries:x,flags:u,write:I,stdinContents:b,stdinResolveDir:v,absWorkingDir:V,nodePaths:ne,mangleCache:Ve(z)}}function rt(e,t,r,c){let p=[],h=Object.create(null);Se(p,t,h,r,c),Be(p,t,h);let u=i(t,h,"sourcemap",Me),x=i(t,h,"sourcefile",P),l=i(t,h,"loader",P),b=i(t,h,"banner",P),v=i(t,h,"footer",P),_=i(t,h,"mangleCache",Q);return G(t,h,`in ${e}() call`),u&&p.push(`--sourcemap=${u===!0?"external":u}`),x&&p.push(`--sourcefile=${x}`),l&&p.push(`--loader=${l}`),b&&p.push(`--banner=${b}`),v&&p.push(`--footer=${v}`),{flags:p,mangleCache:Ve(_)}}function st(e){let t={},r={didClose:!1,reason:""},c={},p=0,h=0,u=new Uint8Array(16*1024),x=0,l=j=>{let m=x+j.length;if(m>u.length){let s=new Uint8Array(m*2);s.set(u),u=s}u.set(j,x),x+=j.length;let o=0;for(;o+4<=x;){let s=Re(u,o);if(o+4+s>x)break;o+=4,N(u.subarray(o,o+s)),o+=s}o>0&&(u.copyWithin(0,o,x),x-=o)},b=j=>{r.didClose=!0,j&&(r.reason=": "+(j.message||j));let m="The service was stopped"+r.reason;for(let o in c)c[o](m,null);c={}},v=(j,m,o)=>{if(r.didClose)return o("The service is no longer running"+r.reason,null);let s=p++;c[s]=(f,w)=>{try{o(f,w)}finally{j&&j.unref()}},j&&j.ref(),e.writeToStdin(Oe({id:s,isRequest:!0,value:m}))},_=(j,m)=>{if(r.didClose)throw new Error("The service is no longer running"+r.reason);e.writeToStdin(Oe({id:j,isRequest:!1,value:m}))},M=async(j,m)=>{try{if(m.command==="ping"){_(j,{});return}if(typeof m.key=="number"){let o=t[m.key];if(!o)return;let s=o[m.command];if(s){await s(j,m);return}}throw new Error("Invalid command: "+m.command)}catch(o){let s=[ce(o,e,null,void 0,"")];try{_(j,{errors:s})}catch{}}},R=!0,N=j=>{if(R){R=!1;let o=String.fromCharCode(...j);if(o!=="0.28.2")throw new Error(`Cannot start service: Host version "0.28.2" does not match binary version ${J(o)}`);return}let m=Ye(j);if(m.isRequest)M(m.id,m.value);else{let o=c[m.id];delete c[m.id],m.value.error?o(m.value.error,{}):o(null,m.value)}};return{readFromStdout:l,afterClose:b,service:{buildOrContext:({callName:j,refs:m,options:o,isTTY:s,defaultWD:f,callback:w})=>{let O=0,T=h++,d={},g={ref(){++O===1&&m&&m.ref()},unref(){--O===0&&(delete t[T],m&&m.unref())}};t[T]=d,g.ref(),it(j,T,v,_,g,e,d,o,s,f,(S,n)=>{try{w(S,n)}finally{g.unref()}})},transform:({callName:j,refs:m,input:o,options:s,isTTY:f,fs:w,callback:O})=>{let T=Le(),d=g=>{try{if(typeof o!="string"&&!(o instanceof Uint8Array))throw new Error('The input to "transform" must be a string or a Uint8Array');let{flags:S,mangleCache:n}=rt(j,s,f,Ce),a={command:"transform",flags:S,inputFS:g!==null,input:g!==null?ee(g):typeof o=="string"?ee(o):o};n&&(a.mangleCache=n),v(m,a,(y,k)=>{if(y)return O(new Error(y),null);let A=me(k.errors,T),L=me(k.warnings,T),E=1,V=()=>{if(--E===0){let F={warnings:L,code:k.code,map:k.map,mangleCache:void 0,legalComments:void 0};"legalComments"in k&&(F.legalComments=k?.legalComments),k.mangleCache&&(F.mangleCache=k?.mangleCache),O(null,F)}};if(A.length>0)return O(pe("Transform failed",A,L),null);k.codeFS&&(E++,w.readFile(k.code,(F,I)=>{F!==null?O(F,null):(k.code=I,V())})),k.mapFS&&(E++,w.readFile(k.map,(F,I)=>{F!==null?O(F,null):(k.map=I,V())})),V()})}catch(S){let n=[];try{Se(n,s,{},f,Ce)}catch{}let a=ce(S,e,T,void 0,"");v(m,{command:"error",flags:n,error:a},()=>{a.detail=T.load(a.detail),O(pe("Transform failed",[a],[]),null)})}};if((typeof o=="string"||o instanceof Uint8Array)&&o.length>1024*1024){let g=d;d=()=>w.writeFile(o,g)}d(null)},formatMessages:({callName:j,refs:m,messages:o,options:s,callback:f})=>{if(!s)throw new Error(`Missing second argument in ${j}() call`);let w={},O=i(s,w,"kind",P),T=i(s,w,"color",W),d=i(s,w,"terminalWidth",ue),g=i(s,w,"logStyle",P);if(G(s,w,`in ${j}() call`),O===void 0)throw new Error(`Missing "kind" in ${j}() call`);if(O!=="error"&&O!=="warning")throw new Error(`Expected "kind" to be "error" or "warning" in ${j}() call`);let S={command:"format-msgs",messages:ae(o,"messages",null,"",d),isWarning:O==="warning"};T!==void 0&&(S.color=T),d!==void 0&&(S.terminalWidth=d),g!==void 0&&(S.logStyle=g),v(m,S,(n,a)=>{if(n)return f(new Error(n),null);f(null,a.messages)})},analyzeMetafile:({callName:j,refs:m,metafile:o,options:s,callback:f})=>{s===void 0&&(s={});let w={},O=i(s,w,"color",W),T=i(s,w,"verbose",W);G(s,w,`in ${j}() call`);let d={command:"analyze-metafile",metafile:o};O!==void 0&&(d.color=O),T!==void 0&&(d.verbose=T),v(m,d,(g,S)=>{if(g)return f(new Error(g),null);f(null,S.result)})}}}}function it(e,t,r,c,p,h,u,x,l,b,v){let _=Le(),M=e==="context",R=(D,$)=>{let B=[];try{Se(B,x,{},l,Pe)}catch{}let j=ce(D,h,_,void 0,$);r(p,{command:"error",flags:B,error:j},()=>{j.detail=_.load(j.detail),v(pe(M?"Context failed":"Build failed",[j],[]),null)})},N;if(typeof x=="object"){let D=x.plugins;if(D!==void 0){if(!Array.isArray(D))return R(new Error('"plugins" must be an array'),"");N=D}}if(N&&N.length>0){if(h.isSync)return R(new Error("Cannot use plugins in synchronous API calls"),"");lt(t,r,c,p,h,u,x,N,_).then(D=>{if(!D.ok)return R(D.error,D.pluginName);try{U(D.requestPlugins,D.runOnEndCallbacks,D.scheduleOnDisposeCallbacks)}catch($){R($,"")}},D=>R(D,""));return}try{U(null,(D,$)=>$([],[]),()=>{})}catch(D){R(D,"")}function U(D,$,B){let j=h.hasFS,{entries:m,flags:o,write:s,stdinContents:f,stdinResolveDir:w,absWorkingDir:O,nodePaths:T,mangleCache:d}=nt(e,x,l,Pe,j);if(s&&!h.hasFS)throw new Error('The "write" option is unavailable in this environment');let g={command:"build",key:t,entries:m,flags:o,write:s,stdinContents:f,stdinResolveDir:w,absWorkingDir:O||b,nodePaths:T,context:M};D&&(g.plugins=D),d&&(g.mangleCache=d);let S=(y,k)=>{let A={errors:me(y.errors,_),warnings:me(y.warnings,_),outputFiles:void 0,metafile:void 0,mangleCache:void 0},L=A.errors.slice(),E=A.warnings.slice();y.outputFiles&&(A.outputFiles=y.outputFiles.map(ot)),y.metafile&&y.metafile.length&&(A.metafile=ct(y.metafile)),y.mangleCache&&(A.mangleCache=y.mangleCache),y.writeToStdout!==void 0&&console.log(fe(y.writeToStdout).replace(/\n$/,"")),$(A,(V,F)=>{if(L.length>0||V.length>0){let I=pe("Build failed",L.concat(V),E.concat(F));return k(I,null,V,F)}k(null,A,V,F)})},n,a;M&&(u["on-end"]=(y,k)=>new Promise(A=>{S(k,(L,E,V,F)=>{let I={errors:V,warnings:F};a&&a(L,E),n=void 0,a=void 0,c(y,I),A()})})),r(p,g,(y,k)=>{if(y)return v(new Error(y),null);if(!M)return S(k,(E,V)=>(B(),v(E,V)));if(k.errors.length>0)return v(pe("Context failed",k.errors,k.warnings),null);let A=!1,L={rebuild:()=>(n||(n=new Promise((E,V)=>{let F;a=(q,z)=>{F||(F=()=>q?V(q):E(z))};let I=()=>{r(p,{command:"rebuild",key:t},(z,ne)=>{z?V(new Error(z)):F?F():I()})};I()})),n),watch:(E={})=>new Promise((V,F)=>{if(!h.hasFS)throw new Error('Cannot use the "watch" API in this environment');let I={},q=i(E,I,"delay",ue);G(E,I,"in watch() call");let z={command:"watch",key:t};q&&(z.delay=q),r(p,z,ne=>{ne?F(new Error(ne)):V(void 0)})}),serve:(E={})=>new Promise((V,F)=>{if(!h.hasFS)throw new Error('Cannot use the "serve" API in this environment');let I={},q=i(E,I,"port",Qe),z=i(E,I,"host",P),ne=i(E,I,"servedir",P),C=i(E,I,"keyfile",P),re=i(E,I,"certfile",P),X=i(E,I,"fallback",P),te=i(E,I,"cors",Q),se=i(E,I,"onRequest",Ie);G(E,I,"in serve() call");let K={command:"serve",key:t,onRequest:!!se};if(q!==void 0&&(K.port=q),z!==void 0&&(K.host=z),ne!==void 0&&(K.servedir=ne),C!==void 0&&(K.keyfile=C),re!==void 0&&(K.certfile=re),X!==void 0&&(K.fallback=X),te){let ge={},de=i(te,ge,"origin",Ne);G(te,ge,'on "cors" object'),Array.isArray(de)?K.corsOrigin=de:de!==void 0&&(K.corsOrigin=[de])}r(p,K,(ge,de)=>{if(ge)return F(new Error(ge));se&&(u["serve-request"]=(ze,Ge)=>{se(Ge.args),c(ze,{})}),V(de)})}),cancel:()=>new Promise(E=>{if(A)return E();r(p,{command:"cancel",key:t},()=>{E()})}),dispose:()=>new Promise(E=>{if(A)return E();A=!0,r(p,{command:"dispose",key:t},()=>{E(),B(),p.unref()})})};p.ref(),v(null,L)})}}var lt=async(e,t,r,c,p,h,u,x,l)=>{let b=[],v=[],_={},M={},R=[],N=0,U=0,D=[],$=!1;x=[...x];for(let m of x){let o={};if(typeof m!="object")throw new Error(`Plugin at index ${U} must be an object`);let s=i(m,o,"name",P);if(typeof s!="string"||s==="")throw new Error(`Plugin at index ${U} is missing a name`);try{let f=i(m,o,"setup",Ie);if(typeof f!="function")throw new Error("Plugin is missing a setup function");G(m,o,`on plugin ${J(s)}`);let w={name:s,onStart:!1,onEnd:!1,onResolve:[],onLoad:[]};U++;let T=f({initialOptions:u,resolve:(d,g={})=>{if(!$)throw new Error('Cannot call "resolve" before plugin setup has completed');if(typeof d!="string")throw new Error("The path to resolve must be a string");let S=Object.create(null),n=i(g,S,"pluginName",P),a=i(g,S,"importer",P),y=i(g,S,"namespace",P),k=i(g,S,"resolveDir",P),A=i(g,S,"kind",P),L=i(g,S,"pluginData",ve),E=i(g,S,"with",Q);return G(g,S,"in resolve() call"),new Promise((V,F)=>{let I={command:"resolve",path:d,key:e,pluginName:s};if(n!=null&&(I.pluginName=n),a!=null&&(I.importer=a),y!=null&&(I.namespace=y),k!=null&&(I.resolveDir=k),A!=null)I.kind=A;else throw new Error('Must specify "kind" when calling "resolve"');L!=null&&(I.pluginData=l.store(L)),E!=null&&(I.with=at(E,"with")),t(c,I,(q,z)=>{q!==null?F(new Error(q)):V({errors:me(z.errors,l),warnings:me(z.warnings,l),path:z.path,external:z.external,sideEffects:z.sideEffects,namespace:z.namespace,suffix:z.suffix,pluginData:l.load(z.pluginData)})})})},onStart(d){let g='This error came from the "onStart" callback registered here:',S=ye(new Error(g),p,"onStart");b.push({name:s,callback:d,note:S}),w.onStart=!0},onEnd(d){let g='This error came from the "onEnd" callback registered here:',S=ye(new Error(g),p,"onEnd");v.push({name:s,callback:d,note:S}),w.onEnd=!0},onResolve(d,g){let S='This error came from the "onResolve" callback registered here:',n=ye(new Error(S),p,"onResolve"),a={},y=i(d,a,"filter",xe),k=i(d,a,"namespace",P);if(G(d,a,`in onResolve() call for plugin ${J(s)}`),y==null)throw new Error("onResolve() call is missing a filter");let A=N++;_[A]={name:s,callback:g,note:n},w.onResolve.push({id:A,filter:ke(y),namespace:k||""})},onLoad(d,g){let S='This error came from the "onLoad" callback registered here:',n=ye(new Error(S),p,"onLoad"),a={},y=i(d,a,"filter",xe),k=i(d,a,"namespace",P);if(G(d,a,`in onLoad() call for plugin ${J(s)}`),y==null)throw new Error("onLoad() call is missing a filter");let A=N++;M[A]={name:s,callback:g,note:n},w.onLoad.push({id:A,filter:ke(y),namespace:k||""})},onDispose(d){R.push(d)},esbuild:p.esbuild});T&&await T,D.push(w)}catch(f){return{ok:!1,error:f,pluginName:s}}}h["on-start"]=async(m,o)=>{l.clear();let s={errors:[],warnings:[]};await Promise.all(b.map(async({name:f,callback:w,note:O})=>{try{let T=await w();if(T!=null){if(typeof T!="object")throw new Error(`Expected onStart() callback in plugin ${J(f)} to return an object`);let d={},g=i(T,d,"errors",le),S=i(T,d,"warnings",le);G(T,d,`from onStart() callback in plugin ${J(f)}`),g!=null&&s.errors.push(...ae(g,"errors",l,f,void 0)),S!=null&&s.warnings.push(...ae(S,"warnings",l,f,void 0))}}catch(T){s.errors.push(ce(T,p,l,O&&O(),f))}})),r(m,s)},h["on-resolve"]=async(m,o)=>{let s={},f="",w,O;for(let T of o.ids)try{({name:f,callback:w,note:O}=_[T]);let d=await w({path:o.path,importer:o.importer,namespace:o.namespace,resolveDir:o.resolveDir,kind:o.kind,pluginData:l.load(o.pluginData),with:o.with});if(d!=null){if(typeof d!="object")throw new Error(`Expected onResolve() callback in plugin ${J(f)} to return an object`);let g={},S=i(d,g,"pluginName",P),n=i(d,g,"path",P),a=i(d,g,"namespace",P),y=i(d,g,"suffix",P),k=i(d,g,"external",W),A=i(d,g,"sideEffects",W),L=i(d,g,"pluginData",ve),E=i(d,g,"errors",le),V=i(d,g,"warnings",le),F=i(d,g,"watchFiles",H),I=i(d,g,"watchDirs",H);G(d,g,`from onResolve() callback in plugin ${J(f)}`),s.id=T,S!=null&&(s.pluginName=S),n!=null&&(s.path=n),a!=null&&(s.namespace=a),y!=null&&(s.suffix=y),k!=null&&(s.external=k),A!=null&&(s.sideEffects=A),L!=null&&(s.pluginData=l.store(L)),E!=null&&(s.errors=ae(E,"errors",l,f,void 0)),V!=null&&(s.warnings=ae(V,"warnings",l,f,void 0)),F!=null&&(s.watchFiles=be(F,"watchFiles")),I!=null&&(s.watchDirs=be(I,"watchDirs"));break}}catch(d){s={id:T,errors:[ce(d,p,l,O&&O(),f)]};break}r(m,s)},h["on-load"]=async(m,o)=>{let s={},f="",w,O;for(let T of o.ids)try{({name:f,callback:w,note:O}=M[T]);let d=await w({path:o.path,namespace:o.namespace,suffix:o.suffix,pluginData:l.load(o.pluginData),with:o.with});if(d!=null){if(typeof d!="object")throw new Error(`Expected onLoad() callback in plugin ${J(f)} to return an object`);let g={},S=i(d,g,"pluginName",P),n=i(d,g,"contents",Fe),a=i(d,g,"resolveDir",P),y=i(d,g,"pluginData",ve),k=i(d,g,"loader",P),A=i(d,g,"errors",le),L=i(d,g,"warnings",le),E=i(d,g,"watchFiles",H),V=i(d,g,"watchDirs",H);G(d,g,`from onLoad() callback in plugin ${J(f)}`),s.id=T,S!=null&&(s.pluginName=S),n instanceof Uint8Array?s.contents=n:n!=null&&(s.contents=ee(n)),a!=null&&(s.resolveDir=a),y!=null&&(s.pluginData=l.store(y)),k!=null&&(s.loader=k),A!=null&&(s.errors=ae(A,"errors",l,f,void 0)),L!=null&&(s.warnings=ae(L,"warnings",l,f,void 0)),E!=null&&(s.watchFiles=be(E,"watchFiles")),V!=null&&(s.watchDirs=be(V,"watchDirs"));break}}catch(d){s={id:T,errors:[ce(d,p,l,O&&O(),f)]};break}r(m,s)};let B=(m,o)=>o([],[]);v.length>0&&(B=(m,o)=>{(async()=>{let s=[],f=[];for(let{name:w,callback:O,note:T}of v){let d,g;try{let S=await O(m);if(S!=null){if(typeof S!="object")throw new Error(`Expected onEnd() callback in plugin ${J(w)} to return an object`);let n={},a=i(S,n,"errors",le),y=i(S,n,"warnings",le);G(S,n,`from onEnd() callback in plugin ${J(w)}`),a!=null&&(d=ae(a,"errors",l,w,void 0)),y!=null&&(g=ae(y,"warnings",l,w,void 0))}}catch(S){d=[ce(S,p,l,T&&T(),w)]}if(d){s.push(...d);try{m.errors.push(...d)}catch{}}if(g){f.push(...g);try{m.warnings.push(...g)}catch{}}}o(s,f)})()});let j=()=>{for(let m of R)setTimeout(()=>m(),0)};return $=!0,{ok:!0,requestPlugins:D,runOnEndCallbacks:B,scheduleOnDisposeCallbacks:j}};function Le(){let e=new Map,t=0;return{clear(){e.clear()},load(r){return e.get(r)},store(r){if(r===void 0)return-1;let c=t++;return e.set(c,r),c}}}function ye(e,t,r){let c,p=!1;return()=>{if(p)return c;p=!0;try{let h=(e.stack+"").split(`
`);h.splice(1,1);let u=We(t,h,r);if(u)return c={text:e.message,location:u},c}catch{}}}function ce(e,t,r,c,p){let h="Internal error",u=null;try{h=(e&&e.message||e)+""}catch{}try{u=We(t,(e.stack+"").split(`
`),"")}catch{}return{id:"",pluginName:p,text:h,location:u,notes:c?[c]:[],detail:r?r.store(e):-1}}function We(e,t,r){let c="    at ";if(e.readFileSync&&!t[0].startsWith(c)&&t[1].startsWith(c))for(let p=1;p<t.length;p++){let h=t[p];if(h.startsWith(c))for(h=h.slice(c.length);;){let u=/^(?:new |async )?\S+ \((.*)\)$/.exec(h);if(u){h=u[1];continue}if(u=/^eval at \S+ \((.*)\)(?:, \S+:\d+:\d+)?$/.exec(h),u){h=u[1];continue}if(u=/^(\S+):(\d+):(\d+)$/.exec(h),u){let x;try{x=e.readFileSync(u[1],"utf8")}catch{break}let l=x.split(/\r\n|\r|\n|\u2028|\u2029/)[+u[2]-1]||"",b=+u[3]-1,v=l.slice(b,b+r.length)===r?r.length:0;return{file:u[1],namespace:"file",line:+u[2],column:ee(l.slice(0,b)).length,length:ee(l.slice(b,b+v)).length,lineText:l+`
`+t.slice(1).join(`
`),suggestion:""}}break}}return null}function pe(e,t,r){let c=5;e+=t.length<1?"":` with ${t.length} error${t.length<2?"":"s"}:`+t.slice(0,c+1).map((h,u)=>{if(u===c)return`
...`;if(!h.location)return`
error: ${h.text}`;let{file:x,line:l,column:b}=h.location,v=h.pluginName?`[plugin: ${h.pluginName}] `:"";return`
${x}:${l}:${b}: ERROR: ${v}${h.text}`}).join("");let p=new Error(e);for(let[h,u]of[["errors",t],["warnings",r]])Object.defineProperty(p,h,{configurable:!0,enumerable:!0,get:()=>u,set:x=>Object.defineProperty(p,h,{configurable:!0,enumerable:!0,value:x})});return p}function me(e,t){for(let r of e)r.detail=t.load(r.detail);return e}function Ue(e,t,r){if(e==null)return null;let c={},p=i(e,c,"file",P),h=i(e,c,"namespace",P),u=i(e,c,"line",ue),x=i(e,c,"column",ue),l=i(e,c,"length",ue),b=i(e,c,"lineText",P),v=i(e,c,"suggestion",P);if(G(e,c,t),b){let _=b.slice(0,(x&&x>0?x:0)+(l&&l>0?l:0)+(r&&r>0?r:80));!/[\x7F-\uFFFF]/.test(_)&&!/\n/.test(b)&&(b=_)}return{file:p||"",namespace:h||"",line:u||0,column:x||0,length:l||0,lineText:b||"",suggestion:v||""}}function ae(e,t,r,c,p){let h=[],u=0;for(let x of e){let l={},b=i(x,l,"id",P),v=i(x,l,"pluginName",P),_=i(x,l,"text",P),M=i(x,l,"location",Ae),R=i(x,l,"notes",le),N=i(x,l,"detail",ve),U=`in element ${u} of "${t}"`;G(x,l,U);let D=[];if(R)for(let $ of R){let B={},j=i($,B,"text",P),m=i($,B,"location",Ae);G($,B,U),D.push({text:j||"",location:Ue(m,U,p)})}h.push({id:b||"",pluginName:v||c,text:_||"",location:Ue(M,U,p),notes:D,detail:r?r.store(N):-1}),u++}return h}function be(e,t){let r=[];for(let c of e){if(typeof c!="string")throw new Error(`${J(t)} must be an array of strings`);r.push(c)}return r}function at(e,t){let r=Object.create(null);for(let c in e){let p=e[c];if(typeof p!="string")throw new Error(`key ${J(c)} in object ${J(t)} must be a string`);r[c]=p}return r}function ot({path:e,contents:t,hash:r}){let c=null;return{path:e,contents:t,hash:r,get text(){let p=this.contents;return(c===null||p!==t)&&(t=p,c=fe(p)),c}}}function ke(e){let t=e.source;return e.flags&&(t=`(?${e.flags})${t}`),t}function ct(e){let t;try{t=fe(e)}catch{return He(e)}return JSON.parse(t)}var ut="0.28.2",ft=e=>we().build(e),dt=e=>we().context(e),ht=(e,t)=>we().transform(e,t),mt=(e,t)=>we().formatMessages(e,t),gt=(e,t)=>we().analyzeMetafile(e,t),pt=()=>{throw new Error('The "buildSync" API only works in node')},wt=()=>{throw new Error('The "transformSync" API only works in node')},yt=()=>{throw new Error('The "formatMessagesSync" API only works in node')},bt=()=>{throw new Error('The "analyzeMetafileSync" API only works in node')},vt=()=>(Ee&&Ee(),Promise.resolve()),oe,Ee,_e,we=()=>{if(_e)return _e;throw oe?new Error('You need to wait for the promise returned from "initialize" to be resolved before calling this'):new Error('You need to call "initialize" before calling this')},xt=e=>{e=tt(e||{});let t=e.wasmURL,r=e.wasmModule,c=e.worker!==!1;if(!t&&!r)throw new Error('Must provide either the "wasmURL" option or the "wasmModule" option');if(oe)throw new Error('Cannot call "initialize" more than once');return oe=kt(t||"",r,c),oe.catch(()=>{oe=void 0}),oe},kt=async(e,t,r)=>{let c,p,h=new Promise(_=>p=_);if(r){let _=new Blob([`onmessage=((postMessage) => {
      // Copyright 2018 The Go Authors. All rights reserved.
      // Use of this source code is governed by a BSD-style
      // license that can be found in the LICENSE file.
      let onmessage;
      let globalThis = {};
      for (let o = self; o; o = Object.getPrototypeOf(o))
        for (let k of Object.getOwnPropertyNames(o))
          if (!(k in globalThis))
            Object.defineProperty(globalThis, k, { get: () => self[k] });
      "use strict";
      (() => {
        const enosys = () => {
          const err = new Error("not implemented");
          err.code = "ENOSYS";
          return err;
        };
        if (!globalThis.fs) {
          let outputBuf = "";
          globalThis.fs = {
            constants: { O_WRONLY: -1, O_RDWR: -1, O_CREAT: -1, O_TRUNC: -1, O_APPEND: -1, O_EXCL: -1, O_DIRECTORY: -1 },
            // unused
            writeSync(fd, buf) {
              outputBuf += decoder.decode(buf);
              const nl = outputBuf.lastIndexOf("\\n");
              if (nl != -1) {
                console.log(outputBuf.substring(0, nl));
                outputBuf = outputBuf.substring(nl + 1);
              }
              return buf.length;
            },
            write(fd, buf, offset, length, position, callback) {
              if (offset !== 0 || length !== buf.length || position !== null) {
                callback(enosys());
                return;
              }
              const n = this.writeSync(fd, buf);
              callback(null, n);
            },
            chmod(path, mode, callback) {
              callback(enosys());
            },
            chown(path, uid, gid, callback) {
              callback(enosys());
            },
            close(fd, callback) {
              callback(enosys());
            },
            fchmod(fd, mode, callback) {
              callback(enosys());
            },
            fchown(fd, uid, gid, callback) {
              callback(enosys());
            },
            fstat(fd, callback) {
              callback(enosys());
            },
            fsync(fd, callback) {
              callback(null);
            },
            ftruncate(fd, length, callback) {
              callback(enosys());
            },
            lchown(path, uid, gid, callback) {
              callback(enosys());
            },
            link(path, link, callback) {
              callback(enosys());
            },
            lstat(path, callback) {
              callback(enosys());
            },
            mkdir(path, perm, callback) {
              callback(enosys());
            },
            open(path, flags, mode, callback) {
              callback(enosys());
            },
            read(fd, buffer, offset, length, position, callback) {
              callback(enosys());
            },
            readdir(path, callback) {
              callback(enosys());
            },
            readlink(path, callback) {
              callback(enosys());
            },
            rename(from, to, callback) {
              callback(enosys());
            },
            rmdir(path, callback) {
              callback(enosys());
            },
            stat(path, callback) {
              callback(enosys());
            },
            symlink(path, link, callback) {
              callback(enosys());
            },
            truncate(path, length, callback) {
              callback(enosys());
            },
            unlink(path, callback) {
              callback(enosys());
            },
            utimes(path, atime, mtime, callback) {
              callback(enosys());
            }
          };
        }
        if (!globalThis.process) {
          globalThis.process = {
            getuid() {
              return -1;
            },
            getgid() {
              return -1;
            },
            geteuid() {
              return -1;
            },
            getegid() {
              return -1;
            },
            getgroups() {
              throw enosys();
            },
            pid: -1,
            ppid: -1,
            umask() {
              throw enosys();
            },
            cwd() {
              throw enosys();
            },
            chdir() {
              throw enosys();
            }
          };
        }
        if (!globalThis.path) {
          globalThis.path = {
            resolve(...pathSegments) {
              return pathSegments.join("/");
            }
          };
        }
        if (!globalThis.crypto) {
          throw new Error("globalThis.crypto is not available, polyfill required (crypto.getRandomValues only)");
        }
        if (!globalThis.performance) {
          throw new Error("globalThis.performance is not available, polyfill required (performance.now only)");
        }
        if (!globalThis.TextEncoder) {
          throw new Error("globalThis.TextEncoder is not available, polyfill required");
        }
        if (!globalThis.TextDecoder) {
          throw new Error("globalThis.TextDecoder is not available, polyfill required");
        }
        const encoder = new TextEncoder("utf-8");
        const decoder = new TextDecoder("utf-8");
        globalThis.Go = class {
          constructor() {
            this.argv = ["js"];
            this.env = {};
            this.exit = (code) => {
              if (code !== 0) {
                console.warn("exit code:", code);
              }
            };
            this._exitPromise = new Promise((resolve) => {
              this._resolveExitPromise = resolve;
            });
            this._pendingEvent = null;
            this._scheduledTimeouts = /* @__PURE__ */ new Map();
            this._nextCallbackTimeoutID = 1;
            const setInt64 = (addr, v) => {
              this.mem.setUint32(addr + 0, v, true);
              this.mem.setUint32(addr + 4, Math.floor(v / 4294967296), true);
            };
            const setInt32 = (addr, v) => {
              this.mem.setUint32(addr + 0, v, true);
            };
            const getInt64 = (addr) => {
              const low = this.mem.getUint32(addr + 0, true);
              const high = this.mem.getInt32(addr + 4, true);
              return low + high * 4294967296;
            };
            const loadValue = (addr) => {
              const f = this.mem.getFloat64(addr, true);
              if (f === 0) {
                return void 0;
              }
              if (!isNaN(f)) {
                return f;
              }
              const id = this.mem.getUint32(addr, true);
              return this._values[id];
            };
            const storeValue = (addr, v) => {
              const nanHead = 2146959360;
              if (typeof v === "number" && v !== 0) {
                if (isNaN(v)) {
                  this.mem.setUint32(addr + 4, nanHead, true);
                  this.mem.setUint32(addr, 0, true);
                  return;
                }
                this.mem.setFloat64(addr, v, true);
                return;
              }
              if (v === void 0) {
                this.mem.setFloat64(addr, 0, true);
                return;
              }
              let id = this._ids.get(v);
              if (id === void 0) {
                id = this._idPool.pop();
                if (id === void 0) {
                  id = this._values.length;
                }
                this._values[id] = v;
                this._goRefCounts[id] = 0;
                this._ids.set(v, id);
              }
              this._goRefCounts[id]++;
              let typeFlag = 0;
              switch (typeof v) {
                case "object":
                  if (v !== null) {
                    typeFlag = 1;
                  }
                  break;
                case "string":
                  typeFlag = 2;
                  break;
                case "symbol":
                  typeFlag = 3;
                  break;
                case "function":
                  typeFlag = 4;
                  break;
              }
              this.mem.setUint32(addr + 4, nanHead | typeFlag, true);
              this.mem.setUint32(addr, id, true);
            };
            const loadSlice = (addr) => {
              const array = getInt64(addr + 0);
              const len = getInt64(addr + 8);
              return new Uint8Array(this._inst.exports.mem.buffer, array, len);
            };
            const loadSliceOfValues = (addr) => {
              const array = getInt64(addr + 0);
              const len = getInt64(addr + 8);
              const a = new Array(len);
              for (let i = 0; i < len; i++) {
                a[i] = loadValue(array + i * 8);
              }
              return a;
            };
            const loadString = (addr) => {
              const saddr = getInt64(addr + 0);
              const len = getInt64(addr + 8);
              return decoder.decode(new DataView(this._inst.exports.mem.buffer, saddr, len));
            };
            const testCallExport = (a, b) => {
              this._inst.exports.testExport0();
              return this._inst.exports.testExport(a, b);
            };
            const timeOrigin = Date.now() - performance.now();
            this.importObject = {
              _gotest: {
                add: (a, b) => a + b,
                callExport: testCallExport
              },
              gojs: {
                // Go's SP does not change as long as no Go code is running. Some operations (e.g. calls, getters and setters)
                // may synchronously trigger a Go event handler. This makes Go code get executed in the middle of the imported
                // function. A goroutine can switch to a new stack if the current stack is too small (see morestack function).
                // This changes the SP, thus we have to update the SP used by the imported function.
                // func wasmExit(code int32)
                "runtime.wasmExit": (sp) => {
                  sp >>>= 0;
                  const code = this.mem.getInt32(sp + 8, true);
                  this.exited = true;
                  delete this._inst;
                  delete this._values;
                  delete this._goRefCounts;
                  delete this._ids;
                  delete this._idPool;
                  this.exit(code);
                },
                // func wasmWrite(fd uintptr, p unsafe.Pointer, n int32)
                "runtime.wasmWrite": (sp) => {
                  sp >>>= 0;
                  const fd = getInt64(sp + 8);
                  const p = getInt64(sp + 16);
                  const n = this.mem.getInt32(sp + 24, true);
                  globalThis.fs.writeSync(fd, new Uint8Array(this._inst.exports.mem.buffer, p, n));
                },
                // func resetMemoryDataView()
                "runtime.resetMemoryDataView": (sp) => {
                  sp >>>= 0;
                  this.mem = new DataView(this._inst.exports.mem.buffer);
                },
                // func nanotime1() int64
                "runtime.nanotime1": (sp) => {
                  sp >>>= 0;
                  setInt64(sp + 8, (timeOrigin + performance.now()) * 1e6);
                },
                // func walltime() (sec int64, nsec int32)
                "runtime.walltime": (sp) => {
                  sp >>>= 0;
                  const msec = (/* @__PURE__ */ new Date()).getTime();
                  setInt64(sp + 8, msec / 1e3);
                  this.mem.setInt32(sp + 16, msec % 1e3 * 1e6, true);
                },
                // func scheduleTimeoutEvent(delay int64) int32
                "runtime.scheduleTimeoutEvent": (sp) => {
                  sp >>>= 0;
                  const id = this._nextCallbackTimeoutID;
                  this._nextCallbackTimeoutID++;
                  this._scheduledTimeouts.set(id, setTimeout(
                    () => {
                      this._resume();
                      while (this._scheduledTimeouts.has(id)) {
                        console.warn("scheduleTimeoutEvent: missed timeout event");
                        this._resume();
                      }
                    },
                    getInt64(sp + 8)
                  ));
                  this.mem.setInt32(sp + 16, id, true);
                },
                // func clearTimeoutEvent(id int32)
                "runtime.clearTimeoutEvent": (sp) => {
                  sp >>>= 0;
                  const id = this.mem.getInt32(sp + 8, true);
                  clearTimeout(this._scheduledTimeouts.get(id));
                  this._scheduledTimeouts.delete(id);
                },
                // func getRandomData(r []byte)
                "runtime.getRandomData": (sp) => {
                  sp >>>= 0;
                  crypto.getRandomValues(loadSlice(sp + 8));
                },
                // func finalizeRef(v ref)
                "syscall/js.finalizeRef": (sp) => {
                  sp >>>= 0;
                  const id = this.mem.getUint32(sp + 8, true);
                  this._goRefCounts[id]--;
                  if (this._goRefCounts[id] === 0) {
                    const v = this._values[id];
                    this._values[id] = null;
                    this._ids.delete(v);
                    this._idPool.push(id);
                  }
                },
                // func stringVal(value string) ref
                "syscall/js.stringVal": (sp) => {
                  sp >>>= 0;
                  storeValue(sp + 24, loadString(sp + 8));
                },
                // func valueGet(v ref, p string) ref
                "syscall/js.valueGet": (sp) => {
                  sp >>>= 0;
                  const result = Reflect.get(loadValue(sp + 8), loadString(sp + 16));
                  sp = this._inst.exports.getsp() >>> 0;
                  storeValue(sp + 32, result);
                },
                // func valueSet(v ref, p string, x ref)
                "syscall/js.valueSet": (sp) => {
                  sp >>>= 0;
                  Reflect.set(loadValue(sp + 8), loadString(sp + 16), loadValue(sp + 32));
                },
                // func valueDelete(v ref, p string)
                "syscall/js.valueDelete": (sp) => {
                  sp >>>= 0;
                  Reflect.deleteProperty(loadValue(sp + 8), loadString(sp + 16));
                },
                // func valueIndex(v ref, i int) ref
                "syscall/js.valueIndex": (sp) => {
                  sp >>>= 0;
                  storeValue(sp + 24, Reflect.get(loadValue(sp + 8), getInt64(sp + 16)));
                },
                // valueSetIndex(v ref, i int, x ref)
                "syscall/js.valueSetIndex": (sp) => {
                  sp >>>= 0;
                  Reflect.set(loadValue(sp + 8), getInt64(sp + 16), loadValue(sp + 24));
                },
                // func valueCall(v ref, m string, args []ref) (ref, bool)
                "syscall/js.valueCall": (sp) => {
                  sp >>>= 0;
                  try {
                    const v = loadValue(sp + 8);
                    const m = Reflect.get(v, loadString(sp + 16));
                    const args = loadSliceOfValues(sp + 32);
                    const result = Reflect.apply(m, v, args);
                    sp = this._inst.exports.getsp() >>> 0;
                    storeValue(sp + 56, result);
                    this.mem.setUint8(sp + 64, 1);
                  } catch (err) {
                    sp = this._inst.exports.getsp() >>> 0;
                    storeValue(sp + 56, err);
                    this.mem.setUint8(sp + 64, 0);
                  }
                },
                // func valueInvoke(v ref, args []ref) (ref, bool)
                "syscall/js.valueInvoke": (sp) => {
                  sp >>>= 0;
                  try {
                    const v = loadValue(sp + 8);
                    const args = loadSliceOfValues(sp + 16);
                    const result = Reflect.apply(v, void 0, args);
                    sp = this._inst.exports.getsp() >>> 0;
                    storeValue(sp + 40, result);
                    this.mem.setUint8(sp + 48, 1);
                  } catch (err) {
                    sp = this._inst.exports.getsp() >>> 0;
                    storeValue(sp + 40, err);
                    this.mem.setUint8(sp + 48, 0);
                  }
                },
                // func valueNew(v ref, args []ref) (ref, bool)
                "syscall/js.valueNew": (sp) => {
                  sp >>>= 0;
                  try {
                    const v = loadValue(sp + 8);
                    const args = loadSliceOfValues(sp + 16);
                    const result = Reflect.construct(v, args);
                    sp = this._inst.exports.getsp() >>> 0;
                    storeValue(sp + 40, result);
                    this.mem.setUint8(sp + 48, 1);
                  } catch (err) {
                    sp = this._inst.exports.getsp() >>> 0;
                    storeValue(sp + 40, err);
                    this.mem.setUint8(sp + 48, 0);
                  }
                },
                // func valueLength(v ref) int
                "syscall/js.valueLength": (sp) => {
                  sp >>>= 0;
                  setInt64(sp + 16, parseInt(loadValue(sp + 8).length));
                },
                // valuePrepareString(v ref) (ref, int)
                "syscall/js.valuePrepareString": (sp) => {
                  sp >>>= 0;
                  const str = encoder.encode(String(loadValue(sp + 8)));
                  storeValue(sp + 16, str);
                  setInt64(sp + 24, str.length);
                },
                // valueLoadString(v ref, b []byte)
                "syscall/js.valueLoadString": (sp) => {
                  sp >>>= 0;
                  const str = loadValue(sp + 8);
                  loadSlice(sp + 16).set(str);
                },
                // func valueInstanceOf(v ref, t ref) bool
                "syscall/js.valueInstanceOf": (sp) => {
                  sp >>>= 0;
                  this.mem.setUint8(sp + 24, loadValue(sp + 8) instanceof loadValue(sp + 16) ? 1 : 0);
                },
                // func copyBytesToGo(dst []byte, src ref) (int, bool)
                "syscall/js.copyBytesToGo": (sp) => {
                  sp >>>= 0;
                  const dst = loadSlice(sp + 8);
                  const src = loadValue(sp + 32);
                  if (!(src instanceof Uint8Array || src instanceof Uint8ClampedArray)) {
                    this.mem.setUint8(sp + 48, 0);
                    return;
                  }
                  const toCopy = src.subarray(0, dst.length);
                  dst.set(toCopy);
                  setInt64(sp + 40, toCopy.length);
                  this.mem.setUint8(sp + 48, 1);
                },
                // func copyBytesToJS(dst ref, src []byte) (int, bool)
                "syscall/js.copyBytesToJS": (sp) => {
                  sp >>>= 0;
                  const dst = loadValue(sp + 8);
                  const src = loadSlice(sp + 16);
                  if (!(dst instanceof Uint8Array || dst instanceof Uint8ClampedArray)) {
                    this.mem.setUint8(sp + 48, 0);
                    return;
                  }
                  const toCopy = src.subarray(0, dst.length);
                  dst.set(toCopy);
                  setInt64(sp + 40, toCopy.length);
                  this.mem.setUint8(sp + 48, 1);
                },
                "debug": (value) => {
                  console.log(value);
                }
              }
            };
          }
          async run(instance) {
            if (!(instance instanceof WebAssembly.Instance)) {
              throw new Error("Go.run: WebAssembly.Instance expected");
            }
            this._inst = instance;
            this.mem = new DataView(this._inst.exports.mem.buffer);
            this._values = [
              // JS values that Go currently has references to, indexed by reference id
              NaN,
              0,
              null,
              true,
              false,
              globalThis,
              this
            ];
            this._goRefCounts = new Array(this._values.length).fill(Infinity);
            this._ids = /* @__PURE__ */ new Map([
              // mapping from JS values to reference ids
              [0, 1],
              [null, 2],
              [true, 3],
              [false, 4],
              [globalThis, 5],
              [this, 6]
            ]);
            this._idPool = [];
            this.exited = false;
            let offset = 4096;
            const strPtr = (str) => {
              const ptr = offset;
              const bytes = encoder.encode(str + "\\0");
              new Uint8Array(this.mem.buffer, offset, bytes.length).set(bytes);
              offset += bytes.length;
              if (offset % 8 !== 0) {
                offset += 8 - offset % 8;
              }
              return ptr;
            };
            const argc = this.argv.length;
            const argvPtrs = [];
            this.argv.forEach((arg) => {
              argvPtrs.push(strPtr(arg));
            });
            argvPtrs.push(0);
            const keys = Object.keys(this.env).sort();
            keys.forEach((key) => {
              argvPtrs.push(strPtr(\`\${key}=\${this.env[key]}\`));
            });
            argvPtrs.push(0);
            const argv = offset;
            argvPtrs.forEach((ptr) => {
              this.mem.setUint32(offset, ptr, true);
              this.mem.setUint32(offset + 4, 0, true);
              offset += 8;
            });
            const wasmMinDataAddr = 4096 + 8192;
            if (offset >= wasmMinDataAddr) {
              throw new Error("total length of command line and environment variables exceeds limit");
            }
            this._inst.exports.run(argc, argv);
            if (this.exited) {
              this._resolveExitPromise();
            }
            await this._exitPromise;
          }
          _resume() {
            if (this.exited) {
              throw new Error("Go program has already exited");
            }
            this._inst.exports.resume();
            if (this.exited) {
              this._resolveExitPromise();
            }
          }
          _makeFuncWrapper(id) {
            const go = this;
            return function() {
              const event = { id, this: this, args: arguments };
              go._pendingEvent = event;
              go._resume();
              return event.result;
            };
          }
        };
      })();
      onmessage = ({ data: wasm }) => {
        let decoder = new TextDecoder();
        let fs = globalThis.fs;
        let stderr = "";
        fs.writeSync = (fd, buffer) => {
          if (fd === 1) {
            postMessage(buffer);
          } else if (fd === 2) {
            stderr += decoder.decode(buffer);
            let parts = stderr.split("\\n");
            if (parts.length > 1) console.log(parts.slice(0, -1).join("\\n"));
            stderr = parts[parts.length - 1];
          } else {
            throw new Error("Bad write");
          }
          return buffer.length;
        };
        let stdin = [];
        let resumeStdin;
        let stdinPos = 0;
        onmessage = ({ data }) => {
          if (data.length > 0) {
            stdin.push(data);
            if (resumeStdin) resumeStdin();
          }
          return go;
        };
        fs.read = (fd, buffer, offset, length, position, callback) => {
          if (fd !== 0 || offset !== 0 || length !== buffer.length || position !== null) {
            throw new Error("Bad read");
          }
          if (stdin.length === 0) {
            resumeStdin = () => fs.read(fd, buffer, offset, length, position, callback);
            return;
          }
          let first = stdin[0];
          let count = Math.max(0, Math.min(length, first.length - stdinPos));
          buffer.set(first.subarray(stdinPos, stdinPos + count), offset);
          stdinPos += count;
          if (stdinPos === first.length) {
            stdin.shift();
            stdinPos = 0;
          }
          callback(null, count);
        };
        let go = new globalThis.Go();
        go.argv = ["", \`--service=\${"0.28.2"}\`];
        tryToInstantiateModule(wasm, go).then(
          (instance) => {
            postMessage(null);
            go.run(instance);
          },
          (error) => {
            postMessage(error);
          }
        );
        return go;
      };
      async function tryToInstantiateModule(wasm, go) {
        if (wasm instanceof WebAssembly.Module) {
          return WebAssembly.instantiate(wasm, go.importObject);
        }
        const res = await fetch(wasm);
        if (!res.ok) throw new Error(\`Failed to download \${JSON.stringify(wasm)}\`);
        if ("instantiateStreaming" in WebAssembly && /^application\\/wasm($|;)/i.test(res.headers.get("Content-Type") || "")) {
          const result2 = await WebAssembly.instantiateStreaming(res, go.importObject);
          return result2.instance;
        }
        const bytes = await res.arrayBuffer();
        const result = await WebAssembly.instantiate(bytes, go.importObject);
        return result.instance;
      }
      return (m) => onmessage(m);
    })(postMessage)`],{type:"text/javascript"});c=new Worker(URL.createObjectURL(_))}else{let _=(R=>{let N,U={};for(let $=self;$;$=Object.getPrototypeOf($))for(let B of Object.getOwnPropertyNames($))B in U||Object.defineProperty(U,B,{get:()=>self[B]});(()=>{let $=()=>{let m=new Error("not implemented");return m.code="ENOSYS",m};if(!U.fs){let m="";U.fs={constants:{O_WRONLY:-1,O_RDWR:-1,O_CREAT:-1,O_TRUNC:-1,O_APPEND:-1,O_EXCL:-1,O_DIRECTORY:-1},writeSync(o,s){m+=j.decode(s);let f=m.lastIndexOf(`
`);return f!=-1&&(console.log(m.substring(0,f)),m=m.substring(f+1)),s.length},write(o,s,f,w,O,T){if(f!==0||w!==s.length||O!==null){T($());return}let d=this.writeSync(o,s);T(null,d)},chmod(o,s,f){f($())},chown(o,s,f,w){w($())},close(o,s){s($())},fchmod(o,s,f){f($())},fchown(o,s,f,w){w($())},fstat(o,s){s($())},fsync(o,s){s(null)},ftruncate(o,s,f){f($())},lchown(o,s,f,w){w($())},link(o,s,f){f($())},lstat(o,s){s($())},mkdir(o,s,f){f($())},open(o,s,f,w){w($())},read(o,s,f,w,O,T){T($())},readdir(o,s){s($())},readlink(o,s){s($())},rename(o,s,f){f($())},rmdir(o,s){s($())},stat(o,s){s($())},symlink(o,s,f){f($())},truncate(o,s,f){f($())},unlink(o,s){s($())},utimes(o,s,f,w){w($())}}}if(U.process||(U.process={getuid(){return-1},getgid(){return-1},geteuid(){return-1},getegid(){return-1},getgroups(){throw $()},pid:-1,ppid:-1,umask(){throw $()},cwd(){throw $()},chdir(){throw $()}}),U.path||(U.path={resolve(...m){return m.join("/")}}),!U.crypto)throw new Error("globalThis.crypto is not available, polyfill required (crypto.getRandomValues only)");if(!U.performance)throw new Error("globalThis.performance is not available, polyfill required (performance.now only)");if(!U.TextEncoder)throw new Error("globalThis.TextEncoder is not available, polyfill required");if(!U.TextDecoder)throw new Error("globalThis.TextDecoder is not available, polyfill required");let B=new TextEncoder("utf-8"),j=new TextDecoder("utf-8");U.Go=class{constructor(){this.argv=["js"],this.env={},this.exit=n=>{n!==0&&console.warn("exit code:",n)},this._exitPromise=new Promise(n=>{this._resolveExitPromise=n}),this._pendingEvent=null,this._scheduledTimeouts=new Map,this._nextCallbackTimeoutID=1;let m=(n,a)=>{this.mem.setUint32(n+0,a,!0),this.mem.setUint32(n+4,Math.floor(a/4294967296),!0)},o=(n,a)=>{this.mem.setUint32(n+0,a,!0)},s=n=>{let a=this.mem.getUint32(n+0,!0),y=this.mem.getInt32(n+4,!0);return a+y*4294967296},f=n=>{let a=this.mem.getFloat64(n,!0);if(a===0)return;if(!isNaN(a))return a;let y=this.mem.getUint32(n,!0);return this._values[y]},w=(n,a)=>{if(typeof a=="number"&&a!==0){if(isNaN(a)){this.mem.setUint32(n+4,2146959360,!0),this.mem.setUint32(n,0,!0);return}this.mem.setFloat64(n,a,!0);return}if(a===void 0){this.mem.setFloat64(n,0,!0);return}let k=this._ids.get(a);k===void 0&&(k=this._idPool.pop(),k===void 0&&(k=this._values.length),this._values[k]=a,this._goRefCounts[k]=0,this._ids.set(a,k)),this._goRefCounts[k]++;let A=0;switch(typeof a){case"object":a!==null&&(A=1);break;case"string":A=2;break;case"symbol":A=3;break;case"function":A=4;break}this.mem.setUint32(n+4,2146959360|A,!0),this.mem.setUint32(n,k,!0)},O=n=>{let a=s(n+0),y=s(n+8);return new Uint8Array(this._inst.exports.mem.buffer,a,y)},T=n=>{let a=s(n+0),y=s(n+8),k=new Array(y);for(let A=0;A<y;A++)k[A]=f(a+A*8);return k},d=n=>{let a=s(n+0),y=s(n+8);return j.decode(new DataView(this._inst.exports.mem.buffer,a,y))},g=(n,a)=>(this._inst.exports.testExport0(),this._inst.exports.testExport(n,a)),S=Date.now()-performance.now();this.importObject={_gotest:{add:(n,a)=>n+a,callExport:g},gojs:{"runtime.wasmExit":n=>{n>>>=0;let a=this.mem.getInt32(n+8,!0);this.exited=!0,delete this._inst,delete this._values,delete this._goRefCounts,delete this._ids,delete this._idPool,this.exit(a)},"runtime.wasmWrite":n=>{n>>>=0;let a=s(n+8),y=s(n+16),k=this.mem.getInt32(n+24,!0);U.fs.writeSync(a,new Uint8Array(this._inst.exports.mem.buffer,y,k))},"runtime.resetMemoryDataView":n=>{n>>>=0,this.mem=new DataView(this._inst.exports.mem.buffer)},"runtime.nanotime1":n=>{n>>>=0,m(n+8,(S+performance.now())*1e6)},"runtime.walltime":n=>{n>>>=0;let a=new Date().getTime();m(n+8,a/1e3),this.mem.setInt32(n+16,a%1e3*1e6,!0)},"runtime.scheduleTimeoutEvent":n=>{n>>>=0;let a=this._nextCallbackTimeoutID;this._nextCallbackTimeoutID++,this._scheduledTimeouts.set(a,setTimeout(()=>{for(this._resume();this._scheduledTimeouts.has(a);)console.warn("scheduleTimeoutEvent: missed timeout event"),this._resume()},s(n+8))),this.mem.setInt32(n+16,a,!0)},"runtime.clearTimeoutEvent":n=>{n>>>=0;let a=this.mem.getInt32(n+8,!0);clearTimeout(this._scheduledTimeouts.get(a)),this._scheduledTimeouts.delete(a)},"runtime.getRandomData":n=>{n>>>=0,crypto.getRandomValues(O(n+8))},"syscall/js.finalizeRef":n=>{n>>>=0;let a=this.mem.getUint32(n+8,!0);if(this._goRefCounts[a]--,this._goRefCounts[a]===0){let y=this._values[a];this._values[a]=null,this._ids.delete(y),this._idPool.push(a)}},"syscall/js.stringVal":n=>{n>>>=0,w(n+24,d(n+8))},"syscall/js.valueGet":n=>{n>>>=0;let a=Reflect.get(f(n+8),d(n+16));n=this._inst.exports.getsp()>>>0,w(n+32,a)},"syscall/js.valueSet":n=>{n>>>=0,Reflect.set(f(n+8),d(n+16),f(n+32))},"syscall/js.valueDelete":n=>{n>>>=0,Reflect.deleteProperty(f(n+8),d(n+16))},"syscall/js.valueIndex":n=>{n>>>=0,w(n+24,Reflect.get(f(n+8),s(n+16)))},"syscall/js.valueSetIndex":n=>{n>>>=0,Reflect.set(f(n+8),s(n+16),f(n+24))},"syscall/js.valueCall":n=>{n>>>=0;try{let a=f(n+8),y=Reflect.get(a,d(n+16)),k=T(n+32),A=Reflect.apply(y,a,k);n=this._inst.exports.getsp()>>>0,w(n+56,A),this.mem.setUint8(n+64,1)}catch(a){n=this._inst.exports.getsp()>>>0,w(n+56,a),this.mem.setUint8(n+64,0)}},"syscall/js.valueInvoke":n=>{n>>>=0;try{let a=f(n+8),y=T(n+16),k=Reflect.apply(a,void 0,y);n=this._inst.exports.getsp()>>>0,w(n+40,k),this.mem.setUint8(n+48,1)}catch(a){n=this._inst.exports.getsp()>>>0,w(n+40,a),this.mem.setUint8(n+48,0)}},"syscall/js.valueNew":n=>{n>>>=0;try{let a=f(n+8),y=T(n+16),k=Reflect.construct(a,y);n=this._inst.exports.getsp()>>>0,w(n+40,k),this.mem.setUint8(n+48,1)}catch(a){n=this._inst.exports.getsp()>>>0,w(n+40,a),this.mem.setUint8(n+48,0)}},"syscall/js.valueLength":n=>{n>>>=0,m(n+16,parseInt(f(n+8).length))},"syscall/js.valuePrepareString":n=>{n>>>=0;let a=B.encode(String(f(n+8)));w(n+16,a),m(n+24,a.length)},"syscall/js.valueLoadString":n=>{n>>>=0;let a=f(n+8);O(n+16).set(a)},"syscall/js.valueInstanceOf":n=>{n>>>=0,this.mem.setUint8(n+24,f(n+8)instanceof f(n+16)?1:0)},"syscall/js.copyBytesToGo":n=>{n>>>=0;let a=O(n+8),y=f(n+32);if(!(y instanceof Uint8Array||y instanceof Uint8ClampedArray)){this.mem.setUint8(n+48,0);return}let k=y.subarray(0,a.length);a.set(k),m(n+40,k.length),this.mem.setUint8(n+48,1)},"syscall/js.copyBytesToJS":n=>{n>>>=0;let a=f(n+8),y=O(n+16);if(!(a instanceof Uint8Array||a instanceof Uint8ClampedArray)){this.mem.setUint8(n+48,0);return}let k=y.subarray(0,a.length);a.set(k),m(n+40,k.length),this.mem.setUint8(n+48,1)},debug:n=>{console.log(n)}}}}async run(m){if(!(m instanceof WebAssembly.Instance))throw new Error("Go.run: WebAssembly.Instance expected");this._inst=m,this.mem=new DataView(this._inst.exports.mem.buffer),this._values=[NaN,0,null,!0,!1,U,this],this._goRefCounts=new Array(this._values.length).fill(1/0),this._ids=new Map([[0,1],[null,2],[!0,3],[!1,4],[U,5],[this,6]]),this._idPool=[],this.exited=!1;let o=4096,s=g=>{let S=o,n=B.encode(g+"\0");return new Uint8Array(this.mem.buffer,o,n.length).set(n),o+=n.length,o%8!==0&&(o+=8-o%8),S},f=this.argv.length,w=[];this.argv.forEach(g=>{w.push(s(g))}),w.push(0),Object.keys(this.env).sort().forEach(g=>{w.push(s(`${g}=${this.env[g]}`))}),w.push(0);let T=o;if(w.forEach(g=>{this.mem.setUint32(o,g,!0),this.mem.setUint32(o+4,0,!0),o+=8}),o>=12288)throw new Error("total length of command line and environment variables exceeds limit");this._inst.exports.run(f,T),this.exited&&this._resolveExitPromise(),await this._exitPromise}_resume(){if(this.exited)throw new Error("Go program has already exited");this._inst.exports.resume(),this.exited&&this._resolveExitPromise()}_makeFuncWrapper(m){let o=this;return function(){let s={id:m,this:this,args:arguments};return o._pendingEvent=s,o._resume(),s.result}}}})(),N=({data:$})=>{let B=new TextDecoder,j=U.fs,m="";j.writeSync=(O,T)=>{if(O===1)R(T);else if(O===2){m+=B.decode(T);let d=m.split(`
`);d.length>1&&console.log(d.slice(0,-1).join(`
`)),m=d[d.length-1]}else throw new Error("Bad write");return T.length};let o=[],s,f=0;N=({data:O})=>(O.length>0&&(o.push(O),s&&s()),w),j.read=(O,T,d,g,S,n)=>{if(O!==0||d!==0||g!==T.length||S!==null)throw new Error("Bad read");if(o.length===0){s=()=>j.read(O,T,d,g,S,n);return}let a=o[0],y=Math.max(0,Math.min(g,a.length-f));T.set(a.subarray(f,f+y),d),f+=y,f===a.length&&(o.shift(),f=0),n(null,y)};let w=new U.Go;return w.argv=["","--service=0.28.2"],D($,w).then(O=>{R(null),w.run(O)},O=>{R(O)}),w};async function D($,B){if($ instanceof WebAssembly.Module)return WebAssembly.instantiate($,B.importObject);let j=await fetch($);if(!j.ok)throw new Error(`Failed to download ${JSON.stringify($)}`);if("instantiateStreaming"in WebAssembly&&/^application\/wasm($|;)/i.test(j.headers.get("Content-Type")||""))return(await WebAssembly.instantiateStreaming(j,B.importObject)).instance;let m=await j.arrayBuffer();return(await WebAssembly.instantiate(m,B.importObject)).instance}return $=>N($)})(R=>c.onmessage({data:R})),M;c={onmessage:null,postMessage:R=>setTimeout(()=>{try{M=_({data:R})}catch(N){p(N)}}),terminate(){if(M)for(let R of M._scheduledTimeouts.values())clearTimeout(R)}}}let u,x,l=new Promise((_,M)=>{u=_,x=M});c.onmessage=({data:_})=>{c.onmessage=({data:M})=>b(M),_?x(_):u()},c.postMessage(t||new URL(e,location.href).toString());let{readFromStdout:b,service:v}=st({writeToStdin(_){c.postMessage(_)},isSync:!1,hasFS:!1,esbuild:je});await l,Ee=()=>{c.terminate(),oe=void 0,Ee=void 0,_e=void 0},_e={build:_=>new Promise((M,R)=>{h.then(R),v.buildOrContext({callName:"build",refs:null,options:_,isTTY:!1,defaultWD:"/",callback:(N,U)=>N?R(N):M(U)})}),context:_=>new Promise((M,R)=>{h.then(R),v.buildOrContext({callName:"context",refs:null,options:_,isTTY:!1,defaultWD:"/",callback:(N,U)=>N?R(N):M(U)})}),transform:(_,M)=>new Promise((R,N)=>{h.then(N),v.transform({callName:"transform",refs:null,input:_,options:M||{},isTTY:!1,fs:{readFile(U,D){D(new Error("Internal error"),null)},writeFile(U,D){D(null)}},callback:(U,D)=>U?N(U):R(D)})}),formatMessages:(_,M)=>new Promise((R,N)=>{h.then(N),v.formatMessages({callName:"formatMessages",refs:null,messages:_,options:M,callback:(U,D)=>U?N(U):R(D)})}),analyzeMetafile:(_,M)=>new Promise((R,N)=>{h.then(N),v.analyzeMetafile({callName:"analyzeMetafile",refs:null,metafile:typeof _=="string"?_:JSON.stringify(_),options:M,callback:(U,D)=>U?N(U):R(D)})})}},Et=je;export{gt as analyzeMetafile,bt as analyzeMetafileSync,ft as build,pt as buildSync,dt as context,Et as default,mt as formatMessages,yt as formatMessagesSync,xt as initialize,vt as stop,ht as transform,wt as transformSync,ut as version};
