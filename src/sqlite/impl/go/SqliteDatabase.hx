package sqlite.impl.go;

import go.Pointer;
import go.database.Sql;
import go.database.sql.DB;
import go.database.sql.Rows;
import go.modernc_org.Sqlite;
import haxe.DynamicAccess;
import haxe.Rest;
import haxe.io.Bytes;
import sqlite.SqliteOptions.SqliteOptArrDyn;
import sqlite.SqliteOptions.SqliteOptBool;
import sqlite.SqliteOptions.SqliteOptDyn;

using StringTools;

class SqliteDatabase extends DatabaseBase {
    private var db:DB;

    public override function open():SqliteOptBool 
    {
        var res = Sql.open("sqlite", this.filename);
        if (res.isOk())
        {
            db = res.tuple().result;
            return Success(new SqliteResult(this, true));
        }
        else
            return Fail(new SqliteError("Error", res.tuple().error.error()));
    }

    public override function exec(sql:String):SqliteOptBool 
    {
        sql = prepareSQL(sql);
        var sqlRes = db.exec(sql);

        if (sqlRes.isOk())
        {
            var res = sqlRes.tuple().result;
            var result = new SqliteResult(this, true);

            result.lastID = res.lastInsertId().tuple().result.toInt();
            result.changes = res.rowsAffected().tuple().result.toInt();

            return Success(result);
        }
        else
        {
            var e = sqlRes.tuple().error;
            return Fail(new SqliteError("Error", "SQLITE_ERROR: " + e));
        }
    }

    public override function get(sql:String, ?param:Dynamic):SqliteOptDyn 
    {
        sql = prepareSQL(sql, param);
        var sqlRes = db.query(sql);

        if (sqlRes.isOk())
        {
            var res = sqlRes.tuple().result;

            if (!res.next())
                return Success(new SqliteResult(this, null));

            var dyna:Dynamic = convertRowToDynamic(res);
            return Success(new SqliteResult(this,dyna));
        }
        else
        {
            var e = sqlRes.tuple().error;
            return Fail(new SqliteError("Error", "SQLITE_ERROR: " + e));
        }
    }

    public override function all(sql:String, ?param:Dynamic):SqliteOptArrDyn 
    {
        sql = prepareSQL(sql, param);
        var sqlRes = db.query(sql);

        if (sqlRes.isOk())
        {
            var res = sqlRes.tuple().result;
            var records = new Array<Dynamic>();

            while(res.next())
            {
                var dyna:Dynamic = convertRowToDynamic(res);
                records.push(dyna);
            }

            return Success(new SqliteResult(this,records));
        }
        else
        {
            var e = sqlRes.tuple().error;
            return Fail(new SqliteError("Error", "SQLITE_ERROR: " + e));
        }
    }

    public override function run(sql:String, ?param:Dynamic):SqliteOptDyn 
    {
        sql = prepareSQL(sql, param);
        var sqlRes = db.exec(sql);

        if (sqlRes.isOk())
        {
            var res = sqlRes.tuple().result;
            var data = null;
            if (sql.indexOf("INSERT ") != -1) 
            {
                var lastInsertedId = res.lastInsertId().tuple().result.toInt();
                data = 
                {
                    lastID: lastInsertedId
                }
            }
            var result = new SqliteResult(this, data);
            result.lastID = res.lastInsertId().tuple().result.toInt();
            result.changes = res.rowsAffected().tuple().result.toInt();
            return Success(result);
        }
        else
        {
            var e = sqlRes.tuple().error;
            return Fail(new SqliteError("Error", "SQLITE_ERROR: " + e));
        }
    }

    private function prepareSQL(sql:String, param:Dynamic = null):String {
        var params = [];
        if (param != null) {
            params = switch (Type.typeof(param)) {
                case TClass(Array):
                    param;
                case _:
                    [param];
            }
        }

        var r = ~/\?/gm;
        sql = r.map(sql, f -> {
            var p:Dynamic = params.shift();
            var v:Any = switch (Type.typeof(p)) {
                case TClass(String):
                    // TODO do more advanced quote application
                    '"$p"';
                case TBool:
                    p == true ? "1" : "0";
                case TFloat:
                    Std.string(p);
                case TInt:
                    Std.string(p);
                case TNull:
                    "NULL";
                case TClass(haxe.io.Bytes):                    
                    var bytes:Bytes = cast p;
                    "X'" + bytes.toHex() + "'";
                case _:
                    trace("UKNONWN:", Type.typeof(p));
                    p;
            }
            return v;
        });
        sql = sql.trim();
        if (!sql.endsWith(";")) {
            sql += ";";
        }
        return sql;
    }

    private var _closed:Bool = false;
    public  override function close():SqliteOptBool {
        if (!_closed) 
        {
            var res = db.close();
            if (res.error() != "")
                return Fail(new SqliteError("Error:", res.error()));

            _closed = true;
        }
        return Success(new SqliteResult(this, true));
    }

    private function convertRowToDynamic(rows:Rows):Dynamic
    {
        var temp:Array<Dynamic> = new Array<Dynamic>();

        var arr = 
        [
            for(i in 0...rows.columns().tuple().result.length) 
            {
                var ha:Dynamic = i;
                temp.push(ha);
                Pointer.addressOf(ha);
            }
        ];

        var restor:Rest<go.Pointer<Dynamic>> = Rest.of(arr);

        rows.scan(...restor);

        var res = new DynamicAccess<Dynamic>();
        var cols = rows.columns().tuple().result;


        for (i in 0...cols.length)
        {
            res.set(cols[i], restor.toArray()[i]);
        }

        return res;
    }

    private function donotcallthis()
    {
        var placeholder = Sqlite.fdatasyncEnabled(); //placeholder so sqlite is imported in go
    }
}
