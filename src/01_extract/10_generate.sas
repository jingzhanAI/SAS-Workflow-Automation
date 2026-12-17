/* Annual synthetic source snapshot. IDs are invented. */
%macro sources;
%if not %length(%superq(edu_source)) %then %do;
data raw.districts;
  length district_name $24;
  do district_id=1 to &edu_districts;
    district_name=cats('District-',put(district_id,z3.));
    output;
  end;
run;

data raw.schools;
  length school_name $24;
  do school_id=1 to &edu_schools;
    district_id=ceil(school_id/10);
    school_name=cats('School-',put(school_id,z4.));
    if school_id=1 and &edu_year>=2027 then school_name='North Campus';
    if school_id=1 and "&edu_fault"="blank" then school_name=' ';
    output;
  end;
run;

data raw.students(keep=student_id grade)
     raw.enrollment(keep=student_id school_id academic_year)
     raw.attendance(keep=student_id academic_year days_present days_possible)
     raw.graduation(keep=student_id academic_year graduated)
     raw.assessments(keep=student_id academic_year subject score);
  length subject $12;
  call streaminit(&edu_seed);
  academic_year=&edu_year;
  do student_id=1 to &edu_n;
    grade=1+mod(student_id-1,12);
    school_id=1+mod(student_id-1+floor((student_id-1)/&edu_schools),&edu_schools);
    output raw.students;
    if student_id=1 and "&edu_fault"="orphan" then school_id=&edu_schools+1;
    output raw.enrollment;
    if student_id=1 and "&edu_fault"="duplicate" then output raw.enrollment;
    days_possible=180;
    days_present=rand('integer',135,180);
    output raw.attendance;
    if grade=12 then do;
      graduated=(rand('uniform') < 0.88);
      output raw.graduation;
    end;
    do subject=' math ','Reading','SCIENCE','Writing';
      score=round(min(100,max(0,rand('normal',75,12))),0.1);
      if student_id=1 and subject='Reading' and "&edu_fault"="score" then score=101;
      output raw.assessments;
    end;
  end;
run;

%end;
%else %do;
  libname incoming "&edu_source" access=readonly;
  proc copy in=incoming out=raw memtype=data;
    select districts schools students enrollment attendance graduation assessments;
  run;
  libname incoming clear;
%end;
%mend;
%sources;
