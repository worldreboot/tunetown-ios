import Foundation
// Test harness only: Linux lacks Apple's simd module. Operations below are the
// standard column-major SIMD matrix/quaternion arithmetic used by production.
func simd_length(_ x:SIMD3<Double>)->Double{sqrt(x.x*x.x+x.y*x.y+x.z*x.z)}
func simd_length(_ x:SIMD4<Double>)->Double{sqrt(simd_length_squared(x))}
func simd_length_squared(_ x:SIMD4<Double>)->Double{x.x*x.x+x.y*x.y+x.z*x.z+x.w*x.w}
func simd_normalize(_ x:SIMD4<Double>)->SIMD4<Double>{x/simd_length(x)}
func simd_max(_ a:SIMD3<Double>,_ b:SIMD3<Double>)->SIMD3<Double>{SIMD3(max(a.x,b.x),max(a.y,b.y),max(a.z,b.z))}
func simd_max(_ a:SIMD4<Double>,_ b:SIMD4<Double>)->SIMD4<Double>{SIMD4(max(a.x,b.x),max(a.y,b.y),max(a.z,b.z),max(a.w,b.w))}
func simd_cross(_ a:SIMD3<Double>,_ b:SIMD3<Double>)->SIMD3<Double>{SIMD3(a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x)}
struct simd_quatd{var vector:SIMD4<Double>;init(vector:SIMD4<Double>){self.vector=vector}}
struct simd_double4x4{
 var columns:(SIMD4<Double>,SIMD4<Double>,SIMD4<Double>,SIMD4<Double>)
 init(columns:(SIMD4<Double>,SIMD4<Double>,SIMD4<Double>,SIMD4<Double>)){self.columns=columns}
 init(_ q:simd_quatd){let x=q.vector.x,y=q.vector.y,z=q.vector.z,w=q.vector.w;columns=(SIMD4(1-2*(y*y+z*z),2*(x*y+w*z),2*(x*z-w*y),0),SIMD4(2*(x*y-w*z),1-2*(x*x+z*z),2*(y*z+w*x),0),SIMD4(2*(x*z+w*y),2*(y*z-w*x),1-2*(x*x+y*y),0),SIMD4(0,0,0,1))}
 subscript(i:Int)->SIMD4<Double>{get{switch i{case 0:return columns.0;case 1:return columns.1;case 2:return columns.2;default:return columns.3}}set{switch i{case 0:columns.0=newValue;case 1:columns.1=newValue;case 2:columns.2=newValue;default:columns.3=newValue}}}
 static func *(_ a:Self,_ b:SIMD4<Double>)->SIMD4<Double>{a.columns.0*b.x+a.columns.1*b.y+a.columns.2*b.z+a.columns.3*b.w}
 static func *(_ a:Self,_ b:Self)->Self{Self(columns:(a*b.columns.0,a*b.columns.1,a*b.columns.2,a*b.columns.3))}
 static func +(_ a:Self,_ b:Self)->Self{Self(columns:(a.columns.0+b.columns.0,a.columns.1+b.columns.1,a.columns.2+b.columns.2,a.columns.3+b.columns.3))}
 static func -(_ a:Self,_ b:Self)->Self{Self(columns:(a.columns.0-b.columns.0,a.columns.1-b.columns.1,a.columns.2-b.columns.2,a.columns.3-b.columns.3))}
 static func *(_ a:Self,_ b:Double)->Self{Self(columns:(a.columns.0*b,a.columns.1*b,a.columns.2*b,a.columns.3*b))}
}
let matrix_identity_double4x4=simd_double4x4(columns:(SIMD4(1,0,0,0),SIMD4(0,1,0,0),SIMD4(0,0,1,0),SIMD4(0,0,0,1)))
struct simd_double3x3{
 var columns:(SIMD3<Double>,SIMD3<Double>,SIMD3<Double>)
 init(columns:(SIMD3<Double>,SIMD3<Double>,SIMD3<Double>)){self.columns=columns}
 static func *(_ a:Self,_ b:SIMD3<Double>)->SIMD3<Double>{a.columns.0*b.x+a.columns.1*b.y+a.columns.2*b.z}
 static func *(_ a:Self,_ b:Self)->Self{Self(columns:(a*b.columns.0,a*b.columns.1,a*b.columns.2))}
}
