CREATE DATABASE WeatherTravel;
USE WeatherTravel;

-- 1. 使用者資料表
CREATE TABLE Users (
    UserID INT IDENTITY(1,1) PRIMARY KEY,
    Email NVARCHAR(255) NOT NULL,
    PasswordHash NVARCHAR(255) NOT NULL,
    DisplayName NVARCHAR(100) NOT NULL,
    PhoneNumber nvarchar(10) NOT NULL,
    CreatedAt DATETIME2 DEFAULT SYSDATETIME()
);

-- 2. 旅遊行程資料表
CREATE TABLE Trips (
    TripID INT IDENTITY(1,1) PRIMARY KEY,
    UserID INT NOT NULL,
    TripName NVARCHAR(200) NOT NULL,
    StartDate DATE NOT NULL,
    EndDate DATE NOT NULL,
    Description NVARCHAR(1000) NULL,
    CreatedAt DATETIME2 DEFAULT SYSDATETIME(),
    FOREIGN KEY (UserID)
        REFERENCES Users(UserID)
);

-- 3. 每日行程資料表
CREATE TABLE TripDays (
    TripDayID INT IDENTITY(1,1) PRIMARY KEY,
    TripID INT NOT NULL,
    DayNumber INT NOT NULL,
    TripDate DATE NOT NULL,
    Title NVARCHAR(200) NULL,
    Note NVARCHAR(1000) NULL,
    FOREIGN KEY (TripID)
        REFERENCES Trips(TripID)
);

-- 4. 景點資料表
CREATE TABLE TripLocations (
    TripLocationID INT IDENTITY(1,1) PRIMARY KEY,
    TripDayID INT NOT NULL,
    GooglePlaceID NVARCHAR(255) NULL,
    PlaceName NVARCHAR(255) NOT NULL,
    Address NVARCHAR(500) NULL,
    Latitude DECIMAL(10,7) NOT NULL,
    Longitude DECIMAL(10,7) NOT NULL,
    PlaceType NVARCHAR(100) NULL,
    ArrivalTime TIME NULL,
    DepartureTime TIME NULL,
    VisitOrder INT NOT NULL,
    TransportType NVARCHAR(30) NULL,
    Note NVARCHAR(1000) NULL,
    FOREIGN KEY (TripDayID)
        REFERENCES TripDays(TripDayID)
);

-- 5. 景點天氣資料表
CREATE TABLE WeatherSnapshots (
    WeatherSnapshotID BIGINT IDENTITY(1,1) PRIMARY KEY,
    TripLocationID INT NOT NULL,
    ForecastTargetTime DATETIME2 NOT NULL,
    Temperature DECIMAL(5,2) NULL,
    FeelsLike DECIMAL(5,2) NULL,
    Humidity INT NULL,
    RainProbability DECIMAL(5,2) NULL,
    WindSpeed DECIMAL(6,2) NULL,
    WeatherDescription NVARCHAR(255) NULL,
    WeatherCode INT NULL,
    FetchedAt DATETIME2 DEFAULT SYSDATETIME(),
    FOREIGN KEY (TripLocationID)
        REFERENCES TripLocations(TripLocationID)
);

-- 6. 每日旅遊建議
CREATE TABLE DailyTravelAdvice (
    DailyAdviceID BIGINT IDENTITY(1,1) PRIMARY KEY,
    TripDayID INT NOT NULL,
    WeatherSummary NVARCHAR(MAX) NULL,
    OutfitAdvice NVARCHAR(MAX) NULL,
    PackingAdvice NVARCHAR(MAX) NULL,
    WarningAdvice NVARCHAR(MAX) NULL,
    ScheduleAdvice NVARCHAR(MAX) NULL,
    TransportAdvice NVARCHAR(MAX) NULL,
    GeneratedAt DATETIME2 DEFAULT SYSDATETIME(),
    FOREIGN KEY (TripDayID)
        REFERENCES TripDays(TripDayID)
);