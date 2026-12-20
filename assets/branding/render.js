const {chromium}=require('playwright');
(async()=>{const b=await chromium.launch();const p=await b.newPage({viewport:{width:1600,height:1000}});
for(const [svg,png,ic] of [['logo.svg','logo.png',false],['logo-bg.svg','logo-bg.png',false],['icon.svg','icon.png',true]]){
 await p.setViewportSize(ic?{width:1024,height:1024}:{width:1600,height:1000});await p.goto('file:///tmp/logo/'+svg);await p.waitForTimeout(500);
 await p.screenshot({path:'/tmp/logo/'+png,omitBackground:true});}
await b.close();})();
