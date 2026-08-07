from datetime import date, datetime, time, timedelta, timezone
from decimal import Decimal
from typing import List, Optional
import os

import bcrypt, jwt
from fastapi import Depends, FastAPI, HTTPException
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import BaseModel, Field, model_validator
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.database import engine, get_db

app = FastAPI(title="WeatherTravel API", version="1.0.0")
bearer = HTTPBearer()
JWT_SECRET = os.getenv("JWT_SECRET", "CHANGE-THIS-TO-A-RANDOM-SECRET-AT-LEAST-32-CHARS")
JWT_ALGORITHM = "HS256"
class RegisterRequest(BaseModel):
    username: str = Field(min_length=3, max_length=100, pattern=r"^[A-Za-z0-9_.-]+$")
    password: str = Field(min_length=8, max_length=72)
    display_name: str = Field(min_length=1, max_length=100)

class LoginRequest(BaseModel):
    username: str
    password: str

class TripWrite(BaseModel):
    trip_name: str = Field(min_length=1, max_length=200)
    start_date: date
    end_date: date
    description: Optional[str] = Field(default=None, max_length=1000)
    @model_validator(mode="after")
    def dates_are_valid(self):
        if self.end_date < self.start_date: raise ValueError("end_date must be on or after start_date")
        return self

class TripDayWrite(BaseModel):
    day_number: int = Field(ge=1)
    trip_date: date
    title: Optional[str] = Field(default=None, max_length=200)
    note: Optional[str] = Field(default=None, max_length=1000)

class LocationWrite(BaseModel):
    google_place_id: Optional[str] = Field(default=None, max_length=255)
    place_name: str = Field(min_length=1, max_length=255)
    address: Optional[str] = Field(default=None, max_length=500)
    latitude: Decimal
    longitude: Decimal
    place_type: Optional[str] = Field(default=None, max_length=100)
    arrival_time: Optional[time] = None
    departure_time: Optional[time] = None
    visit_order: int = Field(ge=1)
    transport_type: Optional[str] = Field(default=None, max_length=30)
    note: Optional[str] = Field(default=None, max_length=1000)

class ReorderItem(BaseModel):
    trip_location_id: int
    visit_order: int = Field(ge=1)
class ReorderRequest(BaseModel):
    items: List[ReorderItem]

class WeatherSnapshotWrite(BaseModel):
    forecast_target_time: datetime
    temperature: Optional[Decimal] = None
    feels_like: Optional[Decimal] = None
    humidity: Optional[int] = Field(default=None, ge=0, le=100)
    rain_probability: Optional[Decimal] = Field(default=None, ge=0, le=100)
    wind_speed: Optional[Decimal] = None
    weather_description: Optional[str] = Field(default=None, max_length=255)
    weather_code: Optional[int] = None

class AdviceWrite(BaseModel):
    weather_summary: Optional[str] = None
    outfit_advice: Optional[str] = None
    packing_advice: Optional[str] = None
    warning_advice: Optional[str] = None
    schedule_advice: Optional[str] = None
    transport_advice: Optional[str] = None

def row_dict(row): return dict(row._mapping) if row else None
def rows(result): return [dict(row._mapping) for row in result]

def current_user(credentials: HTTPAuthorizationCredentials = Depends(bearer)):
    try:
        payload = jwt.decode(credentials.credentials, JWT_SECRET, algorithms=[JWT_ALGORITHM])
        return int(payload["sub"])
    except Exception as exc: raise HTTPException(401, "Invalid or expired token") from exc

def token_for(user_id):
    now = datetime.now(timezone.utc)
    return jwt.encode({"sub": str(user_id), "iat": now, "exp": now + timedelta(days=7)}, JWT_SECRET, algorithm=JWT_ALGORITHM)

def owned_trip(db, trip_id, user_id):
    item = db.execute(text("SELECT * FROM Trips WHERE TripID=:id AND UserID=:uid"), {"id": trip_id, "uid": user_id}).first()
    if not item: raise HTTPException(404, "Trip not found")
    return row_dict(item)

def owned_day(db, day_id, user_id):
    item = db.execute(text("SELECT d.* FROM TripDays d JOIN Trips t ON t.TripID=d.TripID WHERE d.TripDayID=:id AND t.UserID=:uid"), {"id": day_id, "uid": user_id}).first()
    if not item: raise HTTPException(404, "Trip day not found")
    return row_dict(item)

def owned_location(db, location_id, user_id):
    item = db.execute(text("SELECT l.* FROM TripLocations l JOIN TripDays d ON d.TripDayID=l.TripDayID JOIN Trips t ON t.TripID=d.TripID WHERE l.TripLocationID=:id AND t.UserID=:uid"), {"id": location_id, "uid": user_id}).first()
    if not item: raise HTTPException(404, "Location not found")
    return row_dict(item)

@app.get("/")
def root(): return {"message": "FastAPI is running"}

@app.get("/db-test")
def db_test():
    try:
        with engine.connect() as conn:
            return {"status": "success", "database": conn.execute(text("SELECT DB_NAME()" )).scalar(), "users_count": conn.execute(text("SELECT COUNT(*) FROM Users")).scalar()}
    except Exception as exc: return {"status": "error", "message": str(exc)}

@app.post("/auth/register", status_code=201)
def register(body: RegisterRequest, db: Session = Depends(get_db)):
    if db.execute(text("SELECT 1 FROM Users WHERE Username=:u"), {"u": body.username}).first(): raise HTTPException(409, "Username already exists")
    hashed = bcrypt.hashpw(body.password.encode(), bcrypt.gensalt()).decode()
    user_id = db.execute(text("INSERT INTO Users(Email,Username,PasswordHash,DisplayName) OUTPUT INSERTED.UserID VALUES(:e,:u,:h,:d)"), {"e": body.username, "u": body.username, "h": hashed, "d": body.display_name}).scalar()
    db.commit()
    return {"access_token": token_for(user_id), "token_type": "bearer", "user_id": user_id, "display_name": body.display_name}

@app.post("/auth/login")
def login(body: LoginRequest, db: Session = Depends(get_db)):
    user = db.execute(text("SELECT * FROM Users WHERE Username=:u"), {"u": body.username}).mappings().first()
    if not user or not bcrypt.checkpw(body.password.encode(), user["PasswordHash"].encode()): raise HTTPException(401, "Invalid username or password")
    return {"access_token": token_for(user["UserID"]), "token_type": "bearer", "user_id": user["UserID"], "display_name": user["DisplayName"]}

@app.get("/trips")
def list_trips(user_id: int = Depends(current_user), db: Session = Depends(get_db)):
    return rows(db.execute(text("SELECT * FROM Trips WHERE UserID=:u ORDER BY StartDate,TripID"), {"u": user_id}))

@app.post("/trips", status_code=201)
def create_trip(body: TripWrite, user_id: int = Depends(current_user), db: Session = Depends(get_db)):
    trip_id = db.execute(text("INSERT INTO Trips(UserID,TripName,StartDate,EndDate,Description) OUTPUT INSERTED.TripID VALUES(:u,:n,:s,:e,:d)"), {"u": user_id,"n":body.trip_name,"s":body.start_date,"e":body.end_date,"d":body.description}).scalar()
    for offset in range((body.end_date-body.start_date).days+1): db.execute(text("INSERT INTO TripDays(TripID,DayNumber,TripDate,Title) VALUES(:t,:n,:d,:x)"), {"t":trip_id,"n":offset+1,"d":body.start_date+timedelta(days=offset),"x":f"Day {offset+1}"})
    db.commit(); return owned_trip(db, trip_id, user_id)

@app.get("/trips/{trip_id}")
def get_trip(trip_id: int, user_id: int = Depends(current_user), db: Session = Depends(get_db)):
    trip=owned_trip(db,trip_id,user_id); trip["days"]=rows(db.execute(text("SELECT * FROM TripDays WHERE TripID=:t ORDER BY DayNumber"),{"t":trip_id})); return trip

@app.put("/trips/{trip_id}")
def update_trip(trip_id:int, body:TripWrite, user_id:int=Depends(current_user), db:Session=Depends(get_db)):
    owned_trip(db,trip_id,user_id); db.execute(text("UPDATE Trips SET TripName=:n,StartDate=:s,EndDate=:e,Description=:d WHERE TripID=:t"),{"n":body.trip_name,"s":body.start_date,"e":body.end_date,"d":body.description,"t":trip_id}); db.commit(); return get_trip(trip_id,user_id,db)

@app.delete("/trips/{trip_id}", status_code=204)
def delete_trip(trip_id:int,user_id:int=Depends(current_user),db:Session=Depends(get_db)):
    owned_trip(db,trip_id,user_id)
    db.execute(text("DELETE w FROM WeatherSnapshots w JOIN TripLocations l ON l.TripLocationID=w.TripLocationID JOIN TripDays d ON d.TripDayID=l.TripDayID WHERE d.TripID=:t"),{"t":trip_id}); db.execute(text("DELETE a FROM DailyTravelAdvice a JOIN TripDays d ON d.TripDayID=a.TripDayID WHERE d.TripID=:t"),{"t":trip_id}); db.execute(text("DELETE l FROM TripLocations l JOIN TripDays d ON d.TripDayID=l.TripDayID WHERE d.TripID=:t"),{"t":trip_id}); db.execute(text("DELETE FROM TripDays WHERE TripID=:t"),{"t":trip_id}); db.execute(text("DELETE FROM Trips WHERE TripID=:t"),{"t":trip_id}); db.commit()

@app.get("/trip-days/{day_id}")
def get_day(day_id:int,user_id:int=Depends(current_user),db:Session=Depends(get_db)):
    day=owned_day(db,day_id,user_id); day["locations"]=rows(db.execute(text("SELECT * FROM TripLocations WHERE TripDayID=:d ORDER BY VisitOrder"),{"d":day_id})); day["advice"]=row_dict(db.execute(text("SELECT TOP 1 * FROM DailyTravelAdvice WHERE TripDayID=:d ORDER BY GeneratedAt DESC"),{"d":day_id}).first()); return day

@app.put("/trip-days/{day_id}")
def update_day(day_id:int,body:TripDayWrite,user_id:int=Depends(current_user),db:Session=Depends(get_db)):
    owned_day(db,day_id,user_id); db.execute(text("UPDATE TripDays SET DayNumber=:n,TripDate=:d,Title=:t,Note=:x WHERE TripDayID=:id"),{"n":body.day_number,"d":body.trip_date,"t":body.title,"x":body.note,"id":day_id}); db.commit(); return get_day(day_id,user_id,db)

@app.post("/trip-days/{day_id}/locations",status_code=201)
def create_location(day_id:int,body:LocationWrite,user_id:int=Depends(current_user),db:Session=Depends(get_db)):
    owned_day(db,day_id,user_id); values=body.model_dump(); values["day_id"]=day_id
    item=db.execute(text("INSERT INTO TripLocations(TripDayID,GooglePlaceID,PlaceName,Address,Latitude,Longitude,PlaceType,ArrivalTime,DepartureTime,VisitOrder,TransportType,Note) OUTPUT INSERTED.* VALUES(:day_id,:google_place_id,:place_name,:address,:latitude,:longitude,:place_type,:arrival_time,:departure_time,:visit_order,:transport_type,:note)"),values).first(); db.commit(); return row_dict(item)

@app.put("/locations/{location_id}")
def update_location(location_id:int,body:LocationWrite,user_id:int=Depends(current_user),db:Session=Depends(get_db)):
    owned_location(db,location_id,user_id); v=body.model_dump(); v["id"]=location_id; db.execute(text("UPDATE TripLocations SET GooglePlaceID=:google_place_id,PlaceName=:place_name,Address=:address,Latitude=:latitude,Longitude=:longitude,PlaceType=:place_type,ArrivalTime=:arrival_time,DepartureTime=:departure_time,VisitOrder=:visit_order,TransportType=:transport_type,Note=:note WHERE TripLocationID=:id"),v); db.commit(); return owned_location(db,location_id,user_id)

@app.delete("/locations/{location_id}",status_code=204)
def delete_location(location_id:int,user_id:int=Depends(current_user),db:Session=Depends(get_db)):
    owned_location(db,location_id,user_id); db.execute(text("DELETE FROM WeatherSnapshots WHERE TripLocationID=:i"),{"i":location_id}); db.execute(text("DELETE FROM TripLocations WHERE TripLocationID=:i"),{"i":location_id}); db.commit()

@app.put("/trip-days/{day_id}/locations/reorder")
def reorder(day_id:int,body:ReorderRequest,user_id:int=Depends(current_user),db:Session=Depends(get_db)):
    owned_day(db,day_id,user_id); actual={r[0] for r in db.execute(text("SELECT TripLocationID FROM TripLocations WHERE TripDayID=:d"),{"d":day_id})}
    if {x.trip_location_id for x in body.items} != actual or len({x.visit_order for x in body.items}) != len(body.items): raise HTTPException(400,"Payload must contain every location once")
    for item in body.items: db.execute(text("UPDATE TripLocations SET VisitOrder=:o WHERE TripLocationID=:i AND TripDayID=:d"),{"o":item.visit_order,"i":item.trip_location_id,"d":day_id})
    db.commit(); return rows(db.execute(text("SELECT * FROM TripLocations WHERE TripDayID=:d ORDER BY VisitOrder"),{"d":day_id}))

@app.post("/locations/{location_id}/weather-snapshots",status_code=201)
def save_weather(location_id:int,body:WeatherSnapshotWrite,user_id:int=Depends(current_user),db:Session=Depends(get_db)):
    owned_location(db,location_id,user_id); v=body.model_dump(); v["id"]=location_id; item=db.execute(text("INSERT INTO WeatherSnapshots(TripLocationID,ForecastTargetTime,Temperature,FeelsLike,Humidity,RainProbability,WindSpeed,WeatherDescription,WeatherCode) OUTPUT INSERTED.* VALUES(:id,:forecast_target_time,:temperature,:feels_like,:humidity,:rain_probability,:wind_speed,:weather_description,:weather_code)"),v).first(); db.commit(); return row_dict(item)

@app.post("/trip-days/{day_id}/advice",status_code=201)
def save_advice(day_id:int,body:AdviceWrite,user_id:int=Depends(current_user),db:Session=Depends(get_db)):
    owned_day(db,day_id,user_id); db.execute(text("DELETE FROM DailyTravelAdvice WHERE TripDayID=:d"),{"d":day_id}); v=body.model_dump(); v["day_id"]=day_id; item=db.execute(text("INSERT INTO DailyTravelAdvice(TripDayID,WeatherSummary,OutfitAdvice,PackingAdvice,WarningAdvice,ScheduleAdvice,TransportAdvice) OUTPUT INSERTED.* VALUES(:day_id,:weather_summary,:outfit_advice,:packing_advice,:warning_advice,:schedule_advice,:transport_advice)"),v).first(); db.commit(); return row_dict(item)
