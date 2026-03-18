
/* 
 * Gray-Scott
 *
 * A solver of the Gray-Scott model of reaction diffusion.
 *
 * ©2012 pmneila.
 * p.mneila at upm.es
 */

// Canvas.
var canvas;
var canvasQ;
var canvasWidth;
var canvasHeight;

var mMouseX, mMouseY;
var mMouseDown = false;

var mRenderer;
var mScene;
var mCamera;
var mUniforms;
var mColors;
var mColorsNeedUpdate = true;
var mLastTime = 0;

var mTexture1, mTexture2;
var mGSMaterial, mScreenMaterial;
var mScreenQuad;

var mToggled = false;

var mMinusOnes = new THREE.Vector2(-1, -1);

// Some presets.
var presets = [
    { // Default
        //feed: 0.018,
        //kill: 0.051
        feed: 0.037,
        kill: 0.06
    },
    { // Solitons
        feed: 0.03,
        kill: 0.062
    },
    { // Pulsating solitons
        feed: 0.025,
        kill: 0.06
    },
    { // Worms.
        feed: 0.078,
        kill: 0.061
    },
    { // Mazes
        feed: 0.029,
        kill: 0.057
    },
    { // Holes
        feed: 0.039,
        kill: 0.058
    },
    { // Chaos
        feed: 0.026,
        kill: 0.051
    },
    { // Chaos and holes (by clem)
        feed: 0.034,
        kill: 0.056
    },
    { // Moving spots.
        feed: 0.014,
        kill: 0.054
    },
    { // Spots and loops.
        feed: 0.018,
        kill: 0.051
    },
    { // Waves
        feed: 0.014,
        kill: 0.045
    },
    { // The U-Skate World
        feed: 0.062,
        kill: 0.06093
    }
];

// Configuration.
var feed = presets[4].feed;
var kill = presets[7].kill;


function init()
{
   // init_controls();
    
    canvasQ = $('#clock');
    canvas = canvasQ.get(0);
    
    canvas.onmousedown = onMouseDown;
    canvas.onmouseup = onMouseUp;
    canvas.onmousemove = onMouseMove;
    
    mRenderer = new THREE.WebGLRenderer({canvas: canvas, preserveDrawingBuffer: true, antialias: true });
mRenderer.setSize( window.innerWidth*2, window.innerHeight *2 )
    mScene = new THREE.Scene();
    mCamera = new THREE.OrthographicCamera(-0.5, 0.5, 0.5, -0.5, -10000, 10000);
    //mCamera.position.z = 10000;
//mCamera = new THREE.PerspectiveCamera( 50, window.innerWidth / window.innerHeight, 1, 10000 );
				//mCamera.position.set( 0, 0, 500 );
	
    mScene.add(mCamera);
 x = new Date();
var theText = x.getHours( )+ ":" + x.getMinutes();
	theText = 'abf';
var sprite = new THREE.TextSprite({
  textSize: .1,
  redrawInterval: 1,
  texture: {
    text: theText,
    fontFamily: 'Arial, Helvetica, sans-serif',
  },
  material: {
    color: 0xffffff,
    fog: false,
  },
});
//sprite.scale.x = .1;
//sprite.scale.y = .1;
	

mScene.add(sprite);	   
    mUniforms = {
        screenWidth: {type: "f", value: window.innerWidth},
        screenHeight: {type: "f", value: window.innerHeight},
        tSource: {type: "t", value: undefined},
        delta: {type: "f", value: 1.0},
        feed: {type: "f", value: feed},
        kill: {type: "f", value: kill},
        brush: {type: "v2", value: new THREE.Vector2(-10, -10)},
        color1: {type: "v4", value: new THREE.Vector4(1, 1, 1, 1)},
        color2: {type: "v4", value: new THREE.Vector4(0, 0, 0, 0.2)},
        color3: {type: "v4", value: new THREE.Vector4(0, 0, 0, 0.3)},
        color4: {type: "v4", value: new THREE.Vector4(0, 0, 0, 0.4)},
        color5: {type: "v4", value: new THREE.Vector4(0, 0, 0, 0.5)}
    };
    mColors = [mUniforms.color1, mUniforms.color2, mUniforms.color3, mUniforms.color4, mUniforms.color5];
    //$("#gradient").gradient("setUpdateCallback", onUpdatedColor);
    
    mGSMaterial = new THREE.ShaderMaterial({
            uniforms: mUniforms,
            vertexShader: document.getElementById('standardVertexShader').textContent,
            fragmentShader: document.getElementById('gsFragmentShader').textContent,
        });
    mScreenMaterial = new THREE.ShaderMaterial({
                uniforms: mUniforms,
                vertexShader: document.getElementById('standardVertexShader').textContent,
                fragmentShader: document.getElementById('screenFragmentShader').textContent,
            });
    
    var plane = new THREE.PlaneGeometry(1.0, 1.0);
    mScreenQuad = new THREE.Mesh(plane, mScreenMaterial);
   mScene.add(mScreenQuad);
				
/*
				group = new THREE.Group();
				group.position.x =0;
				group.position.y =0;
				group.position.z =10;
				mScene.add( group );
				var textMaterial = new THREE.MeshBasicMaterial( {
					color: new THREE.Color(0, 0, 0 ),
					side: THREE.DoubleSide,
					transparent: true,
					wireframe: false
				} );
				x = new Date();
				var theText = x.getHours( )+ ":" + x.getMinutes() + ":" + x.getSeconds();
				var textShapes = font.generateShapes( theText,.1, 2 );

				var text3d = new THREE.ShapeGeometry( textShapes );
				text3d.computeBoundingBox();
				var centerOffset = -0.5 * ( text3d.boundingBox.max.x - text3d.boundingBox.min.x );
	var centerOffsetY = -0.5 * ( text3d.boundingBox.max.y - text3d.boundingBox.min.y )
				text = new THREE.Mesh( text3d, textMaterial );
				text.needsUpdate = true;
				text.position.x = centerOffset;
				text.position.y = centerOffsetY;
				text.position.z = 0;
				group.add( text );
*/

	
    resize(window.innerWidth,window.innerHeight);
	window.onresize = function(){
		resize(window.innerWidth,window.innerHeight);	
	}   
    render(0);
    mUniforms.brush.value = new THREE.Vector2(.5, 0.5);
    mLastTime = new Date().getTime();
		//mLastTime = 'ABF';
    //requestAnimationFrame(render);
}

var resize = function(width, height)
{
    canvasQ.width(width);
    canvasQ.height(height);
    canvasWidth = canvasQ.width();
    canvasHeight = canvasQ.height();
    
    mRenderer.setSize(canvasWidth, canvasHeight);
    mTexture1 = new THREE.WebGLRenderTarget(canvasWidth/2, canvasHeight/2,
                        {minFilter: THREE.LinearFilter,
                         magFilter: THREE.LinearFilter,
                         format: THREE.RGBAFormat,
                         type: THREE.FloatType});
    mTexture2 = new THREE.WebGLRenderTarget(canvasWidth/2, canvasHeight/2,
                        {minFilter: THREE.LinearFilter,
                         magFilter: THREE.LinearFilter,
                         format: THREE.RGBAFormat,
                         type: THREE.FloatType});
    mTexture1.texture.wrapS = THREE.ClampToEdgeWrapping;
    mTexture1.texture.wrapT = THREE.ClampToEdgeWrapping;
    mTexture2.texture.wrapS = THREE.ClampToEdgeWrapping;
    mTexture2.texture.wrapT = THREE.ClampToEdgeWrapping;
    
    mUniforms.screenWidth.value = canvasWidth;
    mUniforms.screenHeight.value = canvasHeight;
}

var render = function(time)
{
    var dt = (time - mLastTime)/10.0;
    if(dt > 0.8 || dt<=0)
        dt = 0.8;
    mLastTime = time;
	x = new Date();
var theText = x.getHours( )+ ":" + x.getMinutes() + ":" + x.getSeconds();
//	x = new Date();
//var theText = x.getHours( )+ ":" + x.getMinutes() + ":" + x.getSeconds();
	
	mScreenQuad.material = mGSMaterial;
    mUniforms.delta.value = dt;
    mUniforms.feed.value = feed;
    mUniforms.kill.value = kill;
    
    for(var i=0; i<8; ++i)
    {
        if(!mToggled)
        {
            mUniforms.tSource.value = mTexture1.texture;
            mRenderer.render(mScene, mCamera, mTexture2, true);
            mUniforms.tSource.value = mTexture2.texture;
        }
        else
        {
            mUniforms.tSource.value = mTexture2.texture;
            mRenderer.render(mScene, mCamera, mTexture1, true);
            mUniforms.tSource.value = mTexture1.texture;
        }
        
        mToggled = !mToggled;
        mUniforms.brush.value = mMinusOnes;
    }

    
    mScreenQuad.material = mScreenMaterial;
    mRenderer.render(mScene, mCamera);
    
    requestAnimationFrame(render);
}


var onMouseMove = function(e)
{
    var ev = e ? e : window.event;
    
    mMouseX = ev.pageX - canvasQ.offset().left; // these offsets work with
    mMouseY = ev.pageY - canvasQ.offset().top; //  scrolled documents too
    
    //if(mMouseDown)
        mUniforms.brush.value = new THREE.Vector2(mMouseX/canvasWidth, 1-mMouseY/canvasHeight);
}

var onMouseDown = function(e)
{
    var ev = e ? e : window.event;
    mMouseDown = true;
    
    mUniforms.brush.value = new THREE.Vector2(mMouseX/canvasWidth, 1-mMouseY/canvasHeight);
}

var onMouseUp = function(e)
{
    mMouseDown = false;
}

clean = function()
{
    mUniforms.brush.value = new THREE.Vector2(-10, -10);
}
init();