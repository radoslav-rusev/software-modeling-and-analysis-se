create database RaceFacerDW;
go

use RaceFacerDW;
go

--Driver identification, name, category
create table DimDriver(
   DriverKey int identity(1,1) primary key not null,
   DriverID int not null unique,
   LicenceID int,
   FirstName varchar(80),
   LastName varchar(80),
   DateOfBirth date,
   Country varchar(60),
   City varchar(60),
   Category varchar(20)
);

--Track name and location
create table DimTrack(
   TrackKey int identity(1,1) primary key not null,
   TrackID int not null unique,
   TrackName varchar(100),
   Country varchar(60),
   City varchar(60)
);

--Kart specifications
create table DimKart(
   KartKey int identity(1,1) primary key not null,
   KartID int not null unique,
   HorsePower decimal(5,2),
   EngineCapacity int
);

--Session identification and time
create table DimSession(
   SessionKey int identity(1,1) primary key not null,
   SessionID int not null unique,
   SessionTime time,
   SessionHour tinyint
);

--Day, month, quarter and year
create table DimDate(
   DateKey int primary key not null,
   FullDate date not null unique,
   [DayOfMonht] tinyint not null,
   MonthNumber tinyint not null,
   [MonthName] varchar(15) not null,
   QuarterNumber tinyint not null,
   YearNumber smallint not null
);

--Kart class used for comparing session results and products
create table DimKartClass(
   KartClassKey int identity(1,1) primary key not null,
   ClassName varchar(50) not null unique
);

--Individual driver's result in a session: lap time, position, laps completed, gap to leader
create table FactDriverSession(
   DriverSessionFactKey bigint identity(1,1) primary key not null,
   DriverKey int not null,
   SessionKey int not null,
   TrackKey int null,
   KartKey int null,
   KartClassKey int null,
   DateKey int null,
   BestLapSeconds decimal(6,3),
   Position int,
   CompletedLaps int,
         GapToLeaderSeconds decimal(6,3),
      ParticipationCount int not null default 1,
      constraint FK_FDS_Driver foreign key (DriverKey) references DimDriver(DriverKey),
      constraint FK_FDS_Session foreign key (SessionKey) references DimSession(SessionKey),
      constraint FK_FDS_Track foreign key (TrackKey) references DimTrack(TrackKey),
      constraint FK_FDS_Kart foreign key (KartKey) references DimKart(KartKey),
      constraint FK_FDS_Class foreign key (KartClassKey) references DimKartClass(KartClassKey),
      constraint FK_FDS_Date foreign key (DateKey) references DimDate(DateKey),
      constraint UQ_FDS_DriverSession unique (DriverKey, SessionKey),
      constraint CK_FDS_Participation check (ParticipationCount = 1)
);

--Overall session statistcs: participants, total laps, fastest lap
create table FactSession(
   SessionFactKey bigint identity(1,1) primary key not null,
   SessionKey int not null unique,
   TrackKey int null,
   DateKey int null,
   ParticipantCount int not null,
   TotalCompletedLaps int not null,
   FastestLapSeconds decimal(6,3),
   SessionCount int not null default 1,
      constraint FK_FS_Session foreign key (SessionKey) references DimSession(SessionKey),
      constraint FK_FS_Track foreign key (TrackKey) references DimTrack(TrackKey),
      constraint FK_FS_Date foreign key (DateKey) references DimDate(DateKey),
      constraint CK_FS_Count check (SessionCount = 1)
);

--Product prices, durations and kart classes
create table FactKartingProduct(
   ProductFactKey bigint identity(1,1) primary key not null,
   ProductID int not null unique,
   KartClassKey int null,
   DurationMinutes decimal(9,2),
   Price decimal(8,2),
   ProductCount int not null default 1,
      constraint FK_FKP_Class foreign key (KartClassKey) references DimKartClass(KartClassKey),
      constraint CK_FKP_Count check (ProductCount = 1)
);


insert into dbo.DimDriver
   (DriverID, LicenceID, FirstName, LastName, DateOfBirth, Country, City, Category)
select
   d.DriverID, rl.LicenceID, rl.FirstName, rl.LastName,
   rl.DateOfBirth, rl.Country, rl.City, d.Category
from RaceFacerDB.dbo.Driver d
left join RaceFacerDB.dbo.RacingLicence rl on rl.LicenceID = d.LicenceID;


insert into dbo.DimTrack (TrackID, TrackName, Country, City)
select TrackID, [Name], Country, City
from RaceFacerDB.dbo.Track;


insert into dbo.DimKart (KartID, HorsePower, EngineCapacity)
select KartID, HorsePower, EngineCapacity
from RaceFacerDB.dbo.Kart;


insert into dbo.DimSession (SessionID, SessionTime, SessionHour)
select
   SessionID,
   SessionTime,
   cast(datepart(hour, SessionTime) as tinyint)
from RaceFacerDB.dbo.[Session];


insert into dbo.DimDate
   (DateKey, FullDate, [DayOfMonht], MonthNumber, [MonthName], QuarterNumber, YearNumber)
select
   convert(int, convert(varchar(8), s.SessionDate, 112)),
   s.SessionDate,
   cast(datepart(day, s.SessionDate) as tinyint),
   cast(datepart(month, s.SessionDate) as tinyint),
   datename(month, s.SessionDate),
   cast(datepart(quarter, s.SessionDate) as tinyint),
   cast(datepart(year, s.SessionDate) as smallint)
from (
   select distinct SessionDate
   from RaceFacerDB.dbo.[Session]
   where SessionDate is not null
) s;


insert into dbo.DimKartClass (ClassName)
select distinct classes.ClassName
from (
   select nullif(ltrim(rtrim(ClassName)), '') as ClassName
   from RaceFacerDB.dbo.Kart
   union
   select nullif(ltrim(rtrim(ClassKart)), '')
   from RaceFacerDB.dbo.KartingProduct
) classes
where classes.ClassName is not null;



-- 7. FactDriverSession: each source DriverSession becomes one fact row
insert into dbo.FactDriverSession
   (DriverKey, SessionKey, TrackKey, KartKey, KartClassKey, DateKey,
    BestLapSeconds, Position, CompletedLaps, GapToLeaderSeconds, ParticipationCount)
select
   dd.DriverKey,
   dsDim.SessionKey,
   dt.TrackKey,
   dk.KartKey,
   dc.KartClassKey,
   ddate.DateKey,
   ds.BestLap,
   ds.Position,
   ds.CompletedLaps,
   ds.GapToLeader,
   1
from RaceFacerDB.dbo.DriverSession ds
inner join RaceFacerDB.dbo.[Session] s on s.SessionID = ds.SessionID
inner join dbo.DimDriver dd on dd.DriverID = ds.DriverID
inner join dbo.DimSession dsDim on dsDim.SessionID = ds.SessionID
left join dbo.DimTrack dt on dt.TrackID = s.TrackID
left join dbo.DimKart dk on dk.KartID = ds.KartID
left join RaceFacerDB.dbo.Kart k on k.KartID = ds.KartID
left join dbo.DimKartClass dc on dc.ClassName = nullif(ltrim(rtrim(k.ClassName)), '')
left join dbo.DimDate ddate on ddate.FullDate = s.SessionDate;


-- 8. FactSession: aggregate all the participants of each session
insert into dbo.FactSession
   (SessionKey, TrackKey, DateKey, ParticipantCount,
    TotalCompletedLaps, FastestLapSeconds, SessionCount)
select
   dsDim.SessionKey,
   dt.TrackKey,
   ddate.DateKey,
   count(ds.DriverID),
   coalesce(sum(coalesce(ds.CompletedLaps, 0)), 0),
   min(case when ds.BestLap > 0 then ds.BestLap end),
   1
from RaceFacerDB.dbo.[Session] s
inner join dbo.DimSession dsDim on dsDim.SessionID = s.SessionID
left join dbo.DimTrack dt on dt.TrackID = s.TrackID
left join dbo.DimDate ddate on ddate.FullDate = s.SessionDate
left join RaceFacerDB.dbo.DriverSession ds on ds.SessionID = s.SessionID
group by dsDim.SessionKey, dt.TrackKey, ddate.DateKey;


-- 9. FactKartingProduct: prices and duration, classified by kart class
insert into dbo.FactKartingProduct
   (ProductID, KartClassKey, DurationMinutes, Price, ProductCount)
select
   p.ProductID,
   dc.KartClassKey,
   cast(datediff(second, cast('00:00:00' as time), p.Duration) / 60.0 as decimal(9,2)),
   p.Price,
   1
from RaceFacerDB.dbo.KartingProduct p
left join dbo.DimKartClass dc
   on dc.ClassName = nullif(ltrim(rtrim(p.ClassKart)), '');







Select * from DimSession

Select count(*) as DriverSessions
from FactDriverSession;