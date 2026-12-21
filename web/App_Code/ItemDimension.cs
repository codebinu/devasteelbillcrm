using System;

// Display text for the size of an order line or a batch: "Length UOM x Width M", for example "10 FT x 1.22 M", "120 CM x 0.6 M", "3 M x 2 M" (x = multiplication sign).
// Display only: it reads columns that are already stored and never changes a quantity, a UOM conversion, a stock figure or a price.
//   - The length is shown as stored, in the linear unit of the UOM it was entered in: SQFT -> FT, SQMT -> M, SQINCH -> IN (the "SQ" prefix is dropped).
//   - The width is always in metres (sio_width_m / itbh_width_m, see WidthMeters.cs), as stored. A row saved before item-width-meters.sql has no metre
//     width; its older width column (in the linear unit of the UOM) is converted to metres.
//   - Only the length: "10 FT". Only the width: "W 1.22 M". Neither: NULL, so nothing is shown.
// Metres per unit follow WidthMeters.UnitMetres / widthUnitMetres in uom-conversion.js (FT = 0.305, IN = 0.0254). An older width in a UOM that is not
// recognised by name cannot be converted and is not shown.
public static class ItemDimension
{
    // " x " with the multiplication sign as a UTF-8 hex literal: the source stays ASCII and the connection character set does not matter.
    const string Times = "_utf8mb4 X'20C39720'";
    const string MetreNames = "'M','MT','MTR','MTRS','METER','METERS','METRE','METRES'";

    // At most 3 decimals, trailing zeros removed.
    static string Num(string v)
    {
        return "trim(trailing '.' from trim(trailing '0' from cast(cast(" + v + " as decimal(18,3)) as char)))";
    }

    // Sales order line (tbl_sales_items_order alias sio): what the customer typed (tum_id_cust, sio_length_cust_fraction, sio_width_cust_fraction) when a customer UOM
    // is saved, otherwise the line's own UOM and sio_length / sio_width. Add OrderLineJoin(sio, uom) to the FROM clause, then select OrderLine(sio, uom).
    public static string OrderLine(string sio, string uom)
    {
        string cust = "ifnull(" + sio + ".tum_id_cust,0)>0";
        return Sql("if(" + cust + "," + sio + ".sio_length_cust_fraction," + sio + ".sio_length)", sio + ".sio_width_m",
            "if(" + cust + "," + sio + ".sio_width_cust_fraction," + sio + ".sio_width)", uom + ".tum_name");
    }

    public static string OrderLineJoin(string sio, string uom)
    {
        return " left join tbl_item_uom " + uom + " on " + uom + ".tum_id=if(ifnull(" + sio + ".tum_id_cust,0)>0," + sio + ".tum_id_cust," + sio + ".tum_id) ";
    }

    // Batch (tbl_item_batch alias b; purchase and production batches): itbh_length / itbh_width_m / itbh_width in the batch UOM (b.tum_id).
    // Add BatchJoin(b, uom) to the FROM clause, then select Batch(b, uom).
    public static string Batch(string b, string uom)
    {
        return Sql(b + ".itbh_length", b + ".itbh_width_m", b + ".itbh_width", uom + ".tum_name");
    }

    public static string BatchJoin(string b, string uom)
    {
        return " left join tbl_item_uom " + uom + " on " + uom + ".tum_id=" + b + ".tum_id ";
    }

    // SQL expression (without alias) of the display text.
    //   length    length in the linear unit of the UOM (column or expression)
    //   widthM    width in metres, NULL when it was not saved (sio_width_m / itbh_width_m)
    //   widthUnit older width, in the linear unit of the UOM (sio_width / itbh_width ...)
    //   uomName   name of the UOM the length is in (tbl_item_uom.tum_name)
    public static string Sql(string length, string widthM, string widthUnit, string uomName)
    {
        string u = "upper(replace(replace(trim(ifnull(" + uomName + ",'')),' ',''),'.',''))";
        string n = "if(left(" + u + ",2)='SQ',substring(" + u + ",3)," + u + ")";
        string k = "(case when " + n + " in (" + MetreNames + ") then 1 when " + n + " in ('FT','FEET','FOOT') then 0.305 "
            + "when " + n + " in ('IN','INCH','INCHES') then 0.0254 when " + n + "='MM' then 0.001 when " + n + "='CM' then 0.01 end)";
        string label = "(case when " + n + " in (" + MetreNames + ") then 'M' when " + n + " in ('FT','FEET','FOOT') then 'FT' "
            + "when " + n + " in ('IN','INCH','INCHES') then 'IN' else " + n + " end)";
        string w = "(case when ifnull(" + widthM + ",0)>0 then " + widthM + " when ifnull(" + widthUnit + ",0)>0 and " + k + " is not null then " + widthUnit + "*" + k + " end)";
        return "(case when ifnull(" + length + ",0)>0 then concat(trim(concat(" + Num(length) + ",' '," + label + "))," + "if(" + w + ">0,                concat(" + Times + "," + Num(w) + ",' M'),'')) "
                    + "when " + w + ">0 then concat('W '," + Num(w) + ",' M') end)";
    }
}
