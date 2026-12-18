import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json"
};
const json=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers:cors});
const allowedShipmentStatuses=new Set(["awaiting_booking","pickup_requested","pickup_scheduled","picked_up","in_transit","out_for_delivery","delivered","delivery_failed","rto_initiated","returned","cancelled","exception"]);
const allowedSellerStatuses=new Set(["approved","rejected","suspended"]);
const allowedProductStatuses=new Set(["published","rejected","archived"]);

Deno.serve(async(req:Request)=>{
  if(req.method==="OPTIONS") return new Response("ok",{headers:cors});
  if(req.method!=="POST") return json({error:"Method not allowed"},405);
  try{
    const url=Deno.env.get("SUPABASE_URL")!;
    const anon=Deno.env.get("SUPABASE_ANON_KEY")!;
    const service=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const authHeader=req.headers.get("Authorization")||"";
    const token=authHeader.replace(/^Bearer\s+/i,"");
    if(!token) return json({error:"Authentication required"},401);
    const userClient=createClient(url,anon,{global:{headers:{Authorization:"Bearer "+token}},auth:{persistSession:false}});
    const {data:{user},error:userError}=await userClient.auth.getUser(token);
    if(userError||!user) return json({error:"Invalid session"},401);
    const payloadPart=token.split(".")[1];
    const normalized=payloadPart.replace(/-/g,"+").replace(/_/g,"/");
    const claims=JSON.parse(atob(normalized+"=".repeat((4-normalized.length%4)%4)));
    if(claims.aal!=="aal2") return json({error:"Two-factor authentication is required"},403);
    const admin=createClient(url,service,{auth:{persistSession:false}});
    const {data:member,error:memberError}=await admin.from("connectify_admin_users").select("role,is_active").eq("user_id",user.id).eq("is_active",true).maybeSingle();
    if(memberError||!member) return json({error:"Administrator access denied"},403);
    const body=await req.json().catch(()=>({}));
    const action=String(body.action||"");
    const role=member.role;
    const canModerate=["super_admin","seller_moderator"].includes(role);
    const canSupport=["super_admin","support_admin"].includes(role);
    const audit=async(actionName:string,targetType:string,targetId:string,metadata:Record<string,unknown>={})=>{
      await admin.from("connectify_admin_audit_logs").insert({actor_user_id:user.id,action:actionName,target_type:targetType,target_id:targetId,metadata});
    };
    if(action==="overview"){
      if(!canModerate&&!canSupport) return json({error:"Insufficient role"},403);
      const [s,p,o,h]=await Promise.all([
        admin.from("connectify_seller_profiles").select("seller_id",{count:"exact",head:true}),
        admin.from("connectify_products").select("id",{count:"exact",head:true}),
        admin.from("customer_orders").select("id",{count:"exact",head:true}),
        admin.from("connectify_shipments").select("id",{count:"exact",head:true})
      ]);
      return json({counts:{sellers:s.count||0,products:p.count||0,orders:o.count||0,shipments:h.count||0}});
    }
    if(action==="list_sellers"||action==="set_seller_status"){
      if(!canModerate) return json({error:"Seller moderator role required"},403);
      if(action==="list_sellers"){
        const {data,error}=await admin.from("connectify_seller_profiles").select("seller_id,store_name,store_description,support_email,support_phone,verification_status,created_at,profiles:profiles!connectify_seller_profiles_seller_id_fkey(full_name,display_name)").order("created_at",{ascending:false}).limit(200);
        if(error) throw error; return json({data});
      }
      const status=String(body.status||"");
      if(!allowedSellerStatuses.has(status)||!body.seller_id) return json({error:"Invalid seller update"},400);
      const {data,error}=await admin.from("connectify_seller_profiles").update({verification_status:status,admin_note:String(body.note||"").slice(0,1000),updated_at:new Date().toISOString()}).eq("seller_id",body.seller_id).select("seller_id,verification_status").single();
      if(error) throw error; await audit("seller_status_changed","seller",String(body.seller_id),{status,note:String(body.note||"").slice(0,500)}); return json({data});
    }
    if(action==="list_products"||action==="moderate_product"){
      if(!canModerate) return json({error:"Seller moderator role required"},403);
      if(action==="list_products"){
        const {data:products,error}=await admin.from("connectify_products").select("id,seller_id,name,description,category,product_type,price,currency,image_urls,stock_quantity,shipping_mode,shipping_fee,status,created_at").order("created_at",{ascending:false}).limit(250);
        if(error) throw error;
        const sellerIds=[...new Set((products||[]).map((p:any)=>p.seller_id))];
        const {data:sellers}=sellerIds.length?await admin.from("connectify_seller_profiles").select("seller_id,store_name,verification_status").in("seller_id",sellerIds):{data:[]};
        const sellerMap=new Map((sellers||[]).map((s:any)=>[s.seller_id,s]));
        return json({data:(products||[]).map((p:any)=>({...p,connectify_seller_profiles:sellerMap.get(p.seller_id)||null}))});
      }
      const status=String(body.status||"");
      if(!allowedProductStatuses.has(status)||!body.product_id) return json({error:"Invalid product moderation update"},400);
      const {data,error}=await admin.from("connectify_products").update({status,moderation_note:String(body.note||"").slice(0,1000),updated_at:new Date().toISOString()}).eq("id",body.product_id).select("id,status").single();
      if(error) throw error; await audit("product_moderated","product",String(body.product_id),{status,note:String(body.note||"").slice(0,500)}); return json({data});
    }
    if(action==="list_orders"){
      if(!canSupport) return json({error:"Support admin role required"},403);
      const {data,error}=await admin.from("customer_orders").select("id,order_reference,customer_id,business_id,status,total_amount,currency,delivery_type,shipping_amount,delivery_status,created_at,connectify_shipments(id,courier_provider,awb_number,tracking_url,shipment_status,expected_delivery_at)").order("created_at",{ascending:false}).limit(250);
      if(error) throw error; return json({data});
    }
    if(action==="list_shipments"||action==="set_shipment_status"){
      if(!canSupport) return json({error:"Support admin role required"},403);
      if(action==="list_shipments"){
        const {data,error}=await admin.from("connectify_shipments").select("*,customer_orders(order_reference,status,total_amount,currency)").order("created_at",{ascending:false}).limit(250);
        if(error) throw error; return json({data});
      }
      const status=String(body.status||"");
      if(!allowedShipmentStatuses.has(status)||!body.shipment_id) return json({error:"Invalid shipment update"},400);
      const now=new Date().toISOString();
      const {data:shipment,error:loadError}=await admin.from("connectify_shipments").select("id,order_id").eq("id",body.shipment_id).single();
      if(loadError) throw loadError;
      const patch:Record<string,unknown>={shipment_status:status,updated_at:now,last_tracking_at:now};
      if(status==="picked_up") patch.picked_up_at=now;
      if(status==="delivered") patch.delivered_at=now;
      const {data,error}=await admin.from("connectify_shipments").update(patch).eq("id",body.shipment_id).select("*").single();
      if(error) throw error;
      const orderPatch:Record<string,unknown>={delivery_status:status==="pickup_scheduled"?"pickup_requested":status,updated_at:now};
      if(status==="delivered") orderPatch.delivered_at=now;
      await admin.from("customer_orders").update(orderPatch).eq("id",shipment.order_id);
      await admin.from("connectify_shipment_events").insert({shipment_id:shipment.id,event_status:status,description:String(body.description||"Shipment status updated by Connectify support").slice(0,1000),location:String(body.location||"").slice(0,180)||null,occurred_at:now});
      await audit("shipment_status_changed","shipment",String(body.shipment_id),{status,description:String(body.description||"").slice(0,500)});
      return json({data});
    }
    if(action==="list_shipment_events"){
      if(!canSupport||!body.shipment_id) return json({error:"Support admin access and shipment ID required"},403);
      const {data,error}=await admin.from("connectify_shipment_events").select("*").eq("shipment_id",body.shipment_id).order("occurred_at",{ascending:false}).limit(100);
      if(error) throw error; return json({data});
    }
    return json({error:"Unknown action"},400);
  }catch(error){
    return json({error:error instanceof Error?error.message:"Unexpected server error"},500);
  }
});
