from datetime import date, datetime, time, timedelta, timezone
from decimal import Decimal
import os
from uuid import UUID
import bcrypt
import jwt
from fastapi import Depends, FastAPI, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import BaseModel, Field, model_validator
from sqlalchemy import text
from sqlalchemy.orm import Session
from app.database import engine, get_db

app = FastAPI(title="WeatherTravel API", version="1.0.0")
bearer = HTTPBearer()

JWT_SECRET = os.getenv("JWT_SECRET","CHANGE-THIS-TO-A-RANDOM-SECRET-AT-LEAST-32-CHARS",)
JWT_ALGORITHM = "HS256"

# MARK: - Request models
class RegisterRequest(BaseModel):
    username: str = Field(
        min_length=3,
        max_length=100,
        pattern=r"^[A-Za-z0-9_.-]+$",
    )
    password: str = Field(min_length=8, max_length=72)
    display_name: str = Field(min_length=1, max_length=100)


class LoginRequest(BaseModel):
    username: str
    password: str

class PasswordChangeRequest(BaseModel):
    current_password: str
    new_password: str = Field(min_length=8, max_length=72)

class TripWrite(BaseModel):
    trip_name: str = Field(min_length=1, max_length=200)
    start_date: date
    end_date: date
    description: str | None = Field(default=None, max_length=1000)

    @model_validator(mode="after")
    def dates_are_valid(self):
        if self.end_date < self.start_date:
            raise ValueError("end_date must be on or after start_date")
        return self

class TripDayWrite(BaseModel):
    day_number: int = Field(ge=1)
    trip_date: date
    title: str | None = Field(default=None, max_length=200)
    note: str | None = Field(default=None, max_length=1000)

class LocationWrite(BaseModel):
    google_place_id: str | None = Field(default=None, max_length=255)
    place_name: str = Field(min_length=1, max_length=255)
    address: str | None = Field(default=None, max_length=500)
    latitude: Decimal
    longitude: Decimal
    place_type: str | None = Field(default=None, max_length=100)
    arrival_time: time | None = None
    departure_time: time | None = None
    visit_order: int = Field(ge=1)
    transport_type: str | None = Field(default=None, max_length=30)
    note: str | None = Field(default=None, max_length=1000)

class ReorderItem(BaseModel):
    trip_location_id: UUID
    visit_order: int = Field(ge=1)

class ReorderRequest(BaseModel):
    items: list[ReorderItem]

class WeatherSnapshotWrite(BaseModel):
    forecast_target_time: datetime
    temperature: Decimal | None = None
    feels_like: Decimal | None = None
    humidity: int | None = Field(default=None, ge=0, le=100)
    rain_probability: Decimal | None = Field(default=None, ge=0, le=100)
    wind_speed: Decimal | None = None
    weather_description: str | None = Field(default=None, max_length=255)
    weather_code: int | None = None

class AdviceWrite(BaseModel):
    weather_summary: str | None = None
    outfit_advice: str | None = None
    packing_advice: str | None = None
    warning_advice: str | None = None
    schedule_advice: str | None = None
    transport_advice: str | None = None


# MARK: - Helpers
def uuid_text(value: UUID | str) -> str:
    return str(value)

def row_dict(row):
    return dict(row._mapping) if row else None

def rows(result):
    return [dict(row._mapping) for row in result]

def current_user(credentials: HTTPAuthorizationCredentials = Depends(bearer),) -> UUID:
    try:
        payload = jwt.decode(credentials.credentials,JWT_SECRET,algorithms=[JWT_ALGORITHM],)
        return UUID(str(payload["sub"]))
    except Exception as exc:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED,detail="Invalid or expired token",) from exc

def token_for(user_id: UUID | str) -> str:
    now = datetime.now(timezone.utc)
    return jwt.encode(
        {
            "sub": str(user_id),
            "iat": now,
            "exp": now + timedelta(days=7),
        },
        JWT_SECRET,
        algorithm=JWT_ALGORITHM,
    )

def owned_trip(db: Session,trip_id: UUID | str,user_id: UUID | str,):
    item = db.execute(
        text("SELECT * FROM Trips WHERE TripID=:id AND UserID=:uid"),
        {"id": uuid_text(trip_id), "uid": uuid_text(user_id)},
    ).first()
    if not item:
        raise HTTPException(status_code=404, detail="Trip not found")
    return row_dict(item)

def owned_day(db: Session,day_id: UUID | str,user_id: UUID | str,):
    item = db.execute(
        text(
            "SELECT d.* "
            "FROM TripDays d "
            "JOIN Trips t ON t.TripID=d.TripID "
            "WHERE d.TripDayID=:id AND t.UserID=:uid"
        ),
        {"id": uuid_text(day_id), "uid": uuid_text(user_id)},
    ).first()
    if not item:
        raise HTTPException(status_code=404, detail="Trip day not found")
    return row_dict(item)

def owned_location(db: Session,location_id: UUID | str,user_id: UUID | str,):
    item = db.execute(
        text(
            "SELECT l.* "
            "FROM TripLocations l "
            "JOIN TripDays d ON d.TripDayID=l.TripDayID "
            "JOIN Trips t ON t.TripID=d.TripID "
            "WHERE l.TripLocationID=:id AND t.UserID=:uid"
        ),
        {"id": uuid_text(location_id), "uid": uuid_text(user_id)},
    ).first()
    if not item:
        raise HTTPException(status_code=404, detail="Location not found")
    return row_dict(item)


# MARK: - Health check
@app.get("/")
def root():
    return {"message": "FastAPI is running"}

@app.get("/db-test")
def db_test():
    try:
        with engine.connect() as conn:
            return {
                "status": "success",
                "database": conn.execute(text("SELECT DB_NAME()")).scalar(),
                "users_count": conn.execute(
                    text("SELECT COUNT(*) FROM Users")
                ).scalar(),
            }
    except Exception as exc:
        return {"status": "error", "message": str(exc)}

# MARK: - Authentication
@app.post("/auth/register", status_code=status.HTTP_201_CREATED)
def register(body: RegisterRequest, db: Session = Depends(get_db)):
    exists = db.execute(
        text("SELECT 1 FROM Users WHERE Username=:username"),
        {"username": body.username},
    ).first()
    if exists:
        raise HTTPException(status_code=409, detail="Username already exists")

    password_hash = bcrypt.hashpw(
        body.password.encode(),
        bcrypt.gensalt(),
    ).decode()
    user_id = db.execute(
        text(
            "INSERT INTO Users(Username,PasswordHash,DisplayName) "
            "OUTPUT INSERTED.UserID "
            "VALUES(:username,:password_hash,:display_name)"
        ),
        {
            "username": body.username,
            "password_hash": password_hash,
            "display_name": body.display_name,
        },
    ).scalar()
    db.commit()

    return {
        "access_token": token_for(user_id),
        "token_type": "bearer",
        "user_id": str(user_id),
        "display_name": body.display_name,
    }


@app.post("/auth/login")
def login(body: LoginRequest, db: Session = Depends(get_db)):
    user = db.execute(
        text(
            "SELECT * FROM Users "
            "WHERE Username=:username AND IsActive=1"
        ),
        {"username": body.username},
    ).mappings().first()

    if not user or not bcrypt.checkpw(
        body.password.encode(),
        user["PasswordHash"].encode(),
    ):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid username or password",
        )

    return {
        "access_token": token_for(user["UserID"]),
        "token_type": "bearer",
        "user_id": str(user["UserID"]),
        "display_name": user["DisplayName"],
    }


@app.get("/users/me")
def get_profile(
    user_id: UUID = Depends(current_user),
    db: Session = Depends(get_db),
):
    user = db.execute(
        text(
            "SELECT UserID,Username,DisplayName,CreatedAt "
            "FROM Users WHERE UserID=:user_id AND IsActive=1"
        ),
        {"user_id": uuid_text(user_id)},
    ).mappings().first()
    if not user:
        raise HTTPException(status_code=404, detail="User not found")
    return {
        "user_id": str(user["UserID"]),
        "username": user["Username"],
        "display_name": user["DisplayName"],
        "created_at": user["CreatedAt"],
    }


@app.put("/users/me/password", status_code=status.HTTP_204_NO_CONTENT)
def change_password(
    body: PasswordChangeRequest,
    user_id: UUID = Depends(current_user),
    db: Session = Depends(get_db),
):
    user = db.execute(
        text(
            "SELECT PasswordHash FROM Users "
            "WHERE UserID=:user_id AND IsActive=1"
        ),
        {"user_id": uuid_text(user_id)},
    ).mappings().first()
    if not user:
        raise HTTPException(status_code=404, detail="User not found")
    if not bcrypt.checkpw(
        body.current_password.encode(),
        user["PasswordHash"].encode(),
    ):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Current password is incorrect",
        )

    password_hash = bcrypt.hashpw(
        body.new_password.encode(),
        bcrypt.gensalt(),
    ).decode()
    db.execute(
        text(
            "UPDATE Users SET PasswordHash=:password_hash,"
            "UpdatedAt=SYSDATETIME() WHERE UserID=:user_id"
        ),
        {
            "password_hash": password_hash,
            "user_id": uuid_text(user_id),
        },
    )
    db.commit()


# MARK: - Trips
@app.get("/trips")
def list_trips(user_id: UUID = Depends(current_user),db: Session = Depends(get_db),):
    return rows(
        db.execute(
            text(
                "SELECT * FROM Trips "
                "WHERE UserID=:user_id "
                "ORDER BY StartDate,TripID"
            ),
            {"user_id": uuid_text(user_id)},
        )
    )

@app.post("/trips", status_code=status.HTTP_201_CREATED)
def create_trip(body: TripWrite,user_id: UUID = Depends(current_user),db: Session = Depends(get_db),):
    trip_id = db.execute(
        text(
            "INSERT INTO Trips(UserID,TripName,StartDate,EndDate,Description) "
            "OUTPUT INSERTED.TripID "
            "VALUES(:user_id,:name,:start_date,:end_date,:description)"
        ),
        {
            "user_id": uuid_text(user_id),
            "name": body.trip_name,
            "start_date": body.start_date,
            "end_date": body.end_date,
            "description": body.description,
        },
    ).scalar()
    trip_id_value = uuid_text(trip_id)

    for offset in range((body.end_date - body.start_date).days + 1):
        day_number = offset + 1
        db.execute(
            text(
                "INSERT INTO TripDays(TripID,DayNumber,TripDate,Title) "
                "VALUES(:trip_id,:day_number,:trip_date,:title)"
            ),
            {
                "trip_id": trip_id_value,
                "day_number": day_number,
                "trip_date": body.start_date + timedelta(days=offset),
                "title": f"Day {day_number}",
            },
        )
    db.commit()
    return owned_trip(db, trip_id_value, user_id)

@app.get("/trips/{trip_id}")
def get_trip(trip_id: UUID,user_id: UUID = Depends(current_user),db: Session = Depends(get_db),):
    trip_id_value = uuid_text(trip_id)
    trip = owned_trip(db, trip_id_value, user_id)
    trip["days"] = rows(
        db.execute(
            text(
                "SELECT * FROM TripDays "
                "WHERE TripID=:trip_id "
                "ORDER BY DayNumber"
            ),
            {"trip_id": trip_id_value},
        )
    )
    return trip

@app.put("/trips/{trip_id}")
def update_trip(trip_id: UUID,body: TripWrite,user_id: UUID = Depends(current_user),db: Session = Depends(get_db),):
    trip_id_value = uuid_text(trip_id)
    owned_trip(db, trip_id_value, user_id)
    db.execute(
        text(
            "UPDATE Trips "
            "SET TripName=:name,StartDate=:start_date,"
            "EndDate=:end_date,Description=:description "
            "WHERE TripID=:trip_id"
        ),
        {
            "name": body.trip_name,
            "start_date": body.start_date,
            "end_date": body.end_date,
            "description": body.description,
            "trip_id": trip_id_value,
        },
    )
    db.commit()
    return get_trip(trip_id, user_id, db)

@app.delete("/trips/{trip_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_trip(trip_id: UUID,user_id: UUID = Depends(current_user),db: Session = Depends(get_db),):
    trip_id_value = uuid_text(trip_id)
    owned_trip(db, trip_id_value, user_id)
    db.execute(
        text(
            "DELETE w FROM WeatherSnapshots w "
            "JOIN TripLocations l ON l.TripLocationID=w.TripLocationID "
            "JOIN TripDays d ON d.TripDayID=l.TripDayID "
            "WHERE d.TripID=:trip_id"
        ),
        {"trip_id": trip_id_value},
    )
    db.execute(
        text(
            "DELETE a FROM DailyTravelAdvice a "
            "JOIN TripDays d ON d.TripDayID=a.TripDayID "
            "WHERE d.TripID=:trip_id"
        ),
        {"trip_id": trip_id_value},
    )
    db.execute(
        text(
            "DELETE l FROM TripLocations l "
            "JOIN TripDays d ON d.TripDayID=l.TripDayID "
            "WHERE d.TripID=:trip_id"
        ),
        {"trip_id": trip_id_value},
    )
    db.execute(
        text("DELETE FROM TripDays WHERE TripID=:trip_id"),
        {"trip_id": trip_id_value},
    )
    db.execute(
        text("DELETE FROM Trips WHERE TripID=:trip_id"),
        {"trip_id": trip_id_value},
    )
    db.commit()


# MARK: - Trip days
@app.get("/trip-days/{day_id}")
def get_day(day_id: UUID,user_id: UUID = Depends(current_user),db: Session = Depends(get_db),):
    day_id_value = uuid_text(day_id)
    day = owned_day(db, day_id_value, user_id)
    day["locations"] = rows(
        db.execute(
            text(
                "SELECT * FROM TripLocations "
                "WHERE TripDayID=:day_id "
                "ORDER BY VisitOrder"
            ),
            {"day_id": day_id_value},
        )
    )
    day["advice"] = row_dict(
        db.execute(
            text(
                "SELECT TOP 1 * FROM DailyTravelAdvice "
                "WHERE TripDayID=:day_id "
                "ORDER BY GeneratedAt DESC"
            ),
            {"day_id": day_id_value},
        ).first()
    )
    return day

@app.put("/trip-days/{day_id}")
def update_day(day_id: UUID,body: TripDayWrite,user_id: UUID = Depends(current_user),db: Session = Depends(get_db),):
    day_id_value = uuid_text(day_id)
    owned_day(db, day_id_value, user_id)
    db.execute(
        text(
            "UPDATE TripDays "
            "SET DayNumber=:day_number,TripDate=:trip_date,"
            "Title=:title,Note=:note "
            "WHERE TripDayID=:day_id"
        ),
        {
            "day_number": body.day_number,
            "trip_date": body.trip_date,
            "title": body.title,
            "note": body.note,
            "day_id": day_id_value,
        },
    )
    db.commit()
    return get_day(day_id, user_id, db)


@app.post("/trip-days/{day_id}/locations",status_code=status.HTTP_201_CREATED,)
def create_location(day_id: UUID,body: LocationWrite,user_id: UUID = Depends(current_user),db: Session = Depends(get_db),):
    day_id_value = uuid_text(day_id)
    owned_day(db, day_id_value, user_id)
    values = body.model_dump()
    values.pop("google_place_id", None)
    values["day_id"] = day_id_value

    item = db.execute(
        text(
            "INSERT INTO TripLocations("
            "TripDayID,PlaceName,Address,Latitude,Longitude,"
            "PlaceType,ArrivalTime,DepartureTime,VisitOrder,TransportType,Note"
            ") OUTPUT INSERTED.* VALUES("
            ":day_id,:place_name,:address,:latitude,:longitude,"
            ":place_type,:arrival_time,:departure_time,:visit_order,"
            ":transport_type,:note)"
        ),
        values,
    ).first()
    db.commit()
    return row_dict(item)

@app.put("/trip-days/{day_id}/locations/reorder")
def reorder_locations(day_id: UUID,body: ReorderRequest,user_id: UUID = Depends(current_user),db: Session = Depends(get_db),):
    day_id_value = uuid_text(day_id)
    owned_day(db, day_id_value, user_id)
    actual_ids = {
        uuid_text(row[0])
        for row in db.execute(
            text(
                "SELECT TripLocationID FROM TripLocations "
                "WHERE TripDayID=:day_id"
            ),
            {"day_id": day_id_value},
        )
    }
    requested_ids = {uuid_text(item.trip_location_id) for item in body.items}
    requested_orders = {item.visit_order for item in body.items}

    if (
        requested_ids != actual_ids
        or len(requested_orders) != len(body.items)
    ):
        raise HTTPException(
            status_code=400,
            detail="Payload must contain every location once",
        )

    for item in body.items:
        db.execute(
            text(
                "UPDATE TripLocations SET VisitOrder=:visit_order "
                "WHERE TripLocationID=:location_id AND TripDayID=:day_id"
            ),
            {
                "visit_order": item.visit_order,
                "location_id": uuid_text(item.trip_location_id),
                "day_id": day_id_value,
            },
        )

    db.commit()
    return rows(
        db.execute(
            text(
                "SELECT * FROM TripLocations "
                "WHERE TripDayID=:day_id "
                "ORDER BY VisitOrder"
            ),
            {"day_id": day_id_value},
        )
    )


@app.post("/trip-days/{day_id}/advice",status_code=status.HTTP_201_CREATED,)
def save_advice(day_id: UUID,body: AdviceWrite,user_id: UUID = Depends(current_user),db: Session = Depends(get_db),):
    day_id_value = uuid_text(day_id)
    owned_day(db, day_id_value, user_id)

    db.execute(text("DELETE FROM DailyTravelAdvice WHERE TripDayID=:day_id"),{"day_id": day_id_value},)
    values = body.model_dump()
    values.pop("schedule_advice", None)
    values.pop("transport_advice", None)
    values["day_id"] = day_id_value
    item = db.execute(
        text(
            "INSERT INTO DailyTravelAdvice("
            "TripDayID,WeatherSummary,OutfitAdvice,PackingAdvice,"
            "WarningAdvice"
            ") OUTPUT INSERTED.* VALUES("
            ":day_id,:weather_summary,:outfit_advice,:packing_advice,"
            ":warning_advice)"
        ),
        values,
    ).first()
    db.commit()
    return row_dict(item)


# MARK: - Locations
@app.put("/locations/{location_id}")
def update_location(location_id: UUID,body: LocationWrite,user_id: UUID = Depends(current_user),db: Session = Depends(get_db),):
    location_id_value = uuid_text(location_id)
    owned_location(db, location_id_value, user_id)
    values = body.model_dump()
    values.pop("google_place_id", None)
    values["location_id"] = location_id_value

    db.execute(
        text(
            "UPDATE TripLocations SET "
            "PlaceName=:place_name,"
            "Address=:address,Latitude=:latitude,Longitude=:longitude,"
            "PlaceType=:place_type,ArrivalTime=:arrival_time,"
            "DepartureTime=:departure_time,VisitOrder=:visit_order,"
            "TransportType=:transport_type,Note=:note "
            "WHERE TripLocationID=:location_id"
        ),
        values,
    )
    db.commit()
    return owned_location(db, location_id_value, user_id)

@app.delete("/locations/{location_id}",status_code=status.HTTP_204_NO_CONTENT,)
def delete_location(location_id: UUID,user_id: UUID = Depends(current_user),db: Session = Depends(get_db),):
    location_id_value = uuid_text(location_id)
    owned_location(db, location_id_value, user_id)
    db.execute(
        text(
            "DELETE FROM WeatherSnapshots "
            "WHERE TripLocationID=:location_id"
        ),
        {"location_id": location_id_value},
    )
    db.execute(
        text("DELETE FROM TripLocations WHERE TripLocationID=:location_id"),
        {"location_id": location_id_value},
    )
    db.commit()


@app.post("/locations/{location_id}/weather-snapshots",status_code=status.HTTP_201_CREATED,)
def save_weather(location_id: UUID,body: WeatherSnapshotWrite,user_id: UUID = Depends(current_user),db: Session = Depends(get_db),):
    location_id_value = uuid_text(location_id)
    owned_location(db, location_id_value, user_id)
    values = body.model_dump()
    values["location_id"] = location_id_value

    item = db.execute(
        text(
            "INSERT INTO WeatherSnapshots("
            "TripLocationID,ForecastTargetTime,Temperature,FeelsLike,Humidity,"
            "RainProbability,WindSpeed,WeatherDescription,WeatherCode"
            ") OUTPUT INSERTED.* VALUES("
            ":location_id,:forecast_target_time,:temperature,:feels_like,"
            ":humidity,:rain_probability,:wind_speed,:weather_description,"
            ":weather_code)"
        ),
        values,
    ).first()
    db.commit()
    return row_dict(item)